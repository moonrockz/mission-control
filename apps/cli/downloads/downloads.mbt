///|
/// Why a file did not come. No text in it has a login or a query.
#derive(Eq, Debug)
pub(all) enum DownloadProblem {
  /// The server has no file with this address.
  NotThere(String)
  /// The server answered with another status.
  Refused(String, status~ : Int32)
  /// The proxy answered with the status 407.
  ProxyNeedsLogin(@desktop.ProxyAddress)
  /// The proxy did not make a connection to the host.
  ProxyRefused(@desktop.ProxyAddress, host~ : String, status~ : Int32)
  NoProxyConnection(@desktop.ProxyAddress, cause~ : String)
  NoConnection(String, cause~ : String)
  /// The connection ended in the middle of the file.
  Ended(String, cause~ : String)
  /// The server sent nothing for some time.
  Silent(String, seconds~ : Int32)
  TooManyRedirects(String)
  WrongRedirect(String, @desktop.FileAddressError)
  /// The file with the certificates of the user cannot be used.
  WrongCertificates(@core.FolderPath, cause~ : String)
}

///|
/// Raised when a file did not come.
#derive(Eq, Debug)
pub(all) suberror DownloadError {
  DownloadError(DownloadProblem)
}

///|
/// The problem, as text for people.
pub fn DownloadProblem::message(self : DownloadProblem) -> String {
  match self {
    NotThere(address) => "\{address} is not there."
    Refused(address, status~) =>
      "The server did not give \{address}. Its status is \{status}."
    ProxyNeedsLogin(proxy) =>
      "The proxy \{proxy.to_string()} needs a user name and a password. Put them into an environment variable, and give its name in the setting `download.proxy_login`."
    ProxyRefused(proxy, host~, status~) =>
      "The proxy \{proxy.to_string()} did not connect to \{host}. Its status is \{status}."
    NoProxyConnection(proxy, cause~) =>
      "There is no connection to the proxy \{proxy.to_string()}. \{cause}"
    NoConnection(address, cause~) =>
      "There is no connection for \{address}. \{cause}"
    Ended(address, cause~) =>
      "The connection ended before \{address} was complete. \{cause}"
    Silent(address, seconds~) =>
      "The server sent no data for \{seconds} seconds: \{address}"
    TooManyRedirects(address) =>
      "\{address} sends the command to too many other addresses."
    WrongRedirect(address, error) =>
      "\{address} sends the command to a wrong address. \{error.message()}"
    WrongCertificates(file, cause~) =>
      "The file \{file.to_string()} of the setting `download.ca_file` cannot be used. \{cause}"
  }
}

///|
/// The most redirects for one file. GitHub uses two.
let redirect_limit : Int32 = 5

///|
/// Raised when a time is not from one second to one hour.
#derive(Eq, Debug)
pub(all) suberror SilenceLimitError {
  InvalidSilenceLimit(Int32)
}

///|
/// How long a server can send nothing.
#derive(Eq, Debug)
struct SilenceLimit {
  seconds : Int32
}

///|
pub fn SilenceLimit::SilenceLimit(
  seconds : Int32,
) -> SilenceLimit raise SilenceLimitError {
  guard seconds is (1..<=3600) else { raise InvalidSilenceLimit(seconds) }
  { seconds, }
}

///|
/// The limit of the command: 30 seconds.
pub fn SilenceLimit::standard() -> SilenceLimit {
  { seconds: 30, }
}

///|
/// Downloads files with the proxy and the certificates of the user. Each connection of the
/// command to another machine is here.
pub struct Downloads {
  priv proxy : @desktop.ProxyRules
  priv ca_file : @core.FolderPath?
  priv silence : SilenceLimit
  priv logger : &@logging.Logger
}

///|
/// With `ca_file`, the command trusts only the servers with a certificate from this file. The
/// logger gets each address without its query, and no login.
pub fn Downloads::Downloads(
  proxy~ : @desktop.ProxyRules,
  ca_file? : @core.FolderPath,
  silence~ : SilenceLimit = SilenceLimit::standard(),
  logger~ : &@logging.Logger = @logging.null_logger(),
) -> Downloads {
  {
    proxy,
    ca_file,
    silence,
    logger: @logging.with_category(logger, "downloads"),
  }
}

///|
/// Waits for a server, and gives up after some time.
async fn[T] Downloads::wait(
  self : Downloads,
  address : @desktop.FileAddress,
  action : async () -> T,
) -> T {
  match @async.with_timeout_opt(self.silence.seconds * 1000, action) {
    Some(result) => result
    None =>
      raise DownloadError(Silent(address.shown(), seconds=self.silence.seconds))
  }
}

///|
/// The cause of a failure, as a sentence.
fn cause_text(error : Error) -> String {
  match error {
    // A static program cannot load a library, and some small systems have no OpenSSL.
    @tls.TlsError("failed to load OpenSSL") =>
      "The command cannot load OpenSSL, which it needs for an encrypted connection. Install OpenSSL, and use the command for Linux with glibc: the static one (musl) cannot load it"
    @tls.TlsError(text) => "The encrypted connection failed: \{text}"
    error => "\{error}"
  }
}

///|
/// The certificates to trust. The check of the file comes first, because a later error does
/// not name the file.
async fn Downloads::trust(self : Downloads) -> @tls.TrustedRoot {
  guard self.ca_file is Some(file) else { return SystemRoot }
  let path = file.to_string()
  let text = @fs.read_file(path).text() catch {
    error => raise DownloadError(WrongCertificates(file, cause="\{error}"))
  }
  guard text.contains("-----BEGIN CERTIFICATE-----") else {
    raise DownloadError(
      WrongCertificates(file, cause="It has no PEM certificate."),
    )
  }
  CustomPemFile(path)
}

///|
/// The headers of each request. An archive must come as it is, without another compression.
fn headers() -> @http.Headers {
  Map([
    ("User-Agent", "mission-control/\{@contracts.version().to_string()}"),
    ("Accept-Encoding", "identity"),
  ])
}

///|
/// Connects to the proxy. The login is only in the request to the proxy.
async fn connect_proxy(
  proxy : @desktop.Proxy,
  trust : @tls.TrustedRoot,
) -> @http.Client {
  let headers = headers()
  if proxy.login is Some(login) {
    let login = @base64.encode(@utf8.encode(login.expose()))
    headers["Proxy-Authorization"] = "Basic \{login}"
  }
  @http.Client(proxy.address.to_string(), headers~, trust~) catch {
    error =>
      raise DownloadError(
        NoProxyConnection(proxy.address, cause=cause_text(error)),
      )
  }
}

///|
async fn Downloads::connect(
  self : Downloads,
  address : @desktop.FileAddress,
) -> @http.Client {
  let trust = self.trust()
  let rule = self.proxy.proxy_for(address.host())
  match rule {
    Some({ address: proxy, login, }) =>
      self.logger.info(
        "Getting {Address} through the proxy {Proxy} {Login} login",
        [
          address.shown(),
          proxy.to_string(),
          if login is Some(_) {
            "with a"
          } else {
            "without a"
          },
        ],
      )
    None =>
      self.logger.info("Getting {Address} without a proxy", [address.shown()])
  }
  let proxy = match rule {
    Some(proxy) => Some(connect_proxy(proxy, trust))
    None => None
  }
  @http.Client(address.origin(), headers=headers(), proxy?, trust~) catch {
    @http.ProxyError(response) if rule is Some({ address: proxy, .. }) =>
      if response.code == 407 {
        raise DownloadError(ProxyNeedsLogin(proxy))
      } else {
        raise DownloadError(
          ProxyRefused(
            proxy,
            host=address.host().to_string(),
            status=response.code,
          ),
        )
      }
    error =>
      raise DownloadError(
        NoConnection(address.shown(), cause=cause_text(error)),
      )
  }
}

///|
/// Gets a file from its address, or the address to which the server sends the command.
async fn Downloads::step(
  self : Downloads,
  address : @desktop.FileAddress,
  write : async (BytesView) -> Unit,
) -> @desktop.FileAddress? {
  let client = self.wait(address, () => self.connect(address))
  defer client.close()
  let shown = address.shown()
  let response = self.wait(address, () => client.get(address.target())) catch {
    DownloadError(_) as error => raise error
    error => raise DownloadError(NoConnection(shown, cause=cause_text(error)))
  }
  self.logger.debug("{Address} has the status {Status}", [
    shown,
    Json::number(response.code.to_double()),
  ])
  match response.code {
    200 => ()
    301 | 302 | 303 | 307 | 308 => {
      guard response.headers.get("Location") is Some(location) else {
        raise DownloadError(Refused(shown, status=response.code))
      }
      return Some(address.redirect(location)) catch {
        error => raise DownloadError(WrongRedirect(shown, error))
      }
    }
    404 | 410 => raise DownloadError(NotThere(shown))
    status => raise DownloadError(Refused(shown, status~))
  }
  let mut count = 0L
  for ;; {
    let bytes = self.wait(address, () => client.read_some(max_len=0x10000)) catch {
      DownloadError(_) as error => raise error
      error => raise DownloadError(Ended(shown, cause=cause_text(error)))
    }
    guard bytes is Some(bytes) else { break }
    count += bytes.length().to_int64()
    write(bytes)
  }
  self.logger.debug("{Address} gave {Bytes} bytes", [
    shown,
    Json::number(count.to_double()),
  ])
  None
}

///|
/// Gets the bytes of a file in their order. It follows the redirects of the server, and each
/// one has the rules of an address. An error of `write` ends the download and comes out.
pub async fn Downloads::get(
  self : Downloads,
  address : @desktop.FileAddress,
  write~ : async (BytesView) -> Unit,
) -> Unit {
  let mut next = address
  for _ in 0..<=redirect_limit {
    guard self.step(next, write) is Some(other) else { return }
    next = other
  }
  raise DownloadError(TooManyRedirects(address.shown()))
}

///|
pub extend DownloadError with Eq::{not_equal, equal}

///|
pub extend DownloadError with @debug.Debug::{to_repr}

///|
pub extend DownloadProblem with Eq::{not_equal, equal}

///|
pub extend DownloadProblem with @debug.Debug::{to_repr}

///|
pub extend SilenceLimitError with Eq::{not_equal, equal}

///|
pub extend SilenceLimitError with @debug.Debug::{to_repr}

///|
pub extend SilenceLimit with Eq::{not_equal, equal}

///|
pub extend SilenceLimit with @debug.Debug::{to_repr}
