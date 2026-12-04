# cli/downloads Specification

## Purpose
Let the command download files on each network, also behind the proxy of a company, with settings that a cloned repository cannot change and with no password in a file or in the output.

```yaml
# ~/.config/mission-control/mission-control.yaml
download:
  proxy: http://proxy.example.com:8080
  no_proxy: [internal.example.com]
  proxy_login: { env: MY_PROXY_LOGIN }
  ca_file: /etc/ssl/company.pem
```

## Requirements

### Requirement: Proxy setting
WHERE the setting `download.proxy` has the address of an HTTP proxy, the command SHALL send each download through that proxy. WHERE the setting has the value `none`, the command SHALL use no proxy.

#### Scenario: Company proxy
- **WHEN** `download.proxy` is `http://proxy.example.com:8080` and a user runs `mission-control desktop install`
- **THEN** each connection of the command goes to `proxy.example.com:8080`

#### Scenario: No proxy
- **WHEN** `download.proxy` is `none`, and the variable `HTTPS_PROXY` is set
- **THEN** the command connects to the source directly

### Requirement: Proxy variables
WHERE no setting gives a proxy, the command SHALL use the proxy of the variable `HTTPS_PROXY`, or else the one of `ALL_PROXY`. The command SHALL accept the names in upper case and in lower case.

#### Scenario: Variable of the shell
- **WHEN** no file has `download.proxy`, and `https_proxy` is `http://127.0.0.1:8080`
- **THEN** the command uses the proxy `127.0.0.1:8080`

#### Scenario: Setting wins
- **WHEN** `download.proxy` and `HTTPS_PROXY` have different addresses
- **THEN** the command uses the address of `download.proxy`

### Requirement: Hosts without the proxy
WHERE `download.no_proxy` or else the variable `NO_PROXY` has a host name, the command SHALL connect to that host and to its subdomains directly. WHERE the list has `*`, the command SHALL use no proxy. The command SHALL connect to the loopback address of the machine directly.

#### Scenario: Mirror in the company
- **WHEN** the list has `example.com` and the source is `https://mirror.example.com/mission-control`
- **THEN** the command connects to `mirror.example.com` directly

#### Scenario: Similar name
- **WHEN** the list has `example.com` and the source is on `notexample.com`
- **THEN** the command uses the proxy

### Requirement: Proxy login
WHERE the setting `download.proxy_login` names a variable, the command SHALL use the value of that variable as the user name and the password for the proxy. WHERE the address in a proxy variable of the shell has a user name and a password, the command SHALL use these.

#### Scenario: Login from a variable
- **WHEN** `download.proxy_login` is `{ env: MY_PROXY_LOGIN }`, and that variable has `ana:secret`
- **THEN** the proxy gets the user name `ana` and the password `secret`

#### Scenario: Refused login
- **WHEN** the proxy answers with the status 407
- **THEN** the command says that the proxy needs a login, names `download.proxy_login` and exits with 1

### Requirement: Passwords in files
IF the value of `download.proxy` has a user name or a password, THEN the command SHALL refuse the setting, SHALL name its file and `download.proxy_login`, SHALL NOT print the value and SHALL exit with 1.

#### Scenario: Password in the address
- **WHEN** `download.proxy` is `http://ana:secret@proxy.example.com:8080`
- **THEN** the command names the file and `download.proxy_login` and exits with 1, and the output does not have `secret`

### Requirement: Proxy types
IF the address of the proxy does not start with `http://` or `https://`, THEN the command SHALL name the address, SHALL say that it supports HTTP proxies only, and SHALL exit with 1.

#### Scenario: SOCKS proxy
- **WHEN** `ALL_PROXY` is `socks5://127.0.0.1:1080`, and no other proxy is set
- **THEN** the command names `socks5://127.0.0.1:1080` and exits with 1

### Requirement: Certificates
WHERE the setting `download.ca_file` has the path of a file with PEM certificates, the command SHALL trust only the servers with a certificate from this file. IF the file cannot be read, THEN the command SHALL name the file and SHALL exit with 1.

#### Scenario: Mirror with its own certificate
- **WHEN** the source has a certificate of the company, and `download.ca_file` has the root certificate of the company
- **THEN** the command downloads from the source

### Requirement: Encrypted connections
The command SHALL use HTTPS for each download and for each redirect of it. IF a source or a redirect has another scheme, THEN the command SHALL refuse it and SHALL exit with 1. WHERE the host is the loopback address of the machine, the command SHALL accept HTTP also.

#### Scenario: Redirect to HTTP
- **WHEN** a source sends the command to `http://files.example.com/app.tar.gz`
- **THEN** the command does not open this address, and exits with 1

#### Scenario: Relative redirect
- **WHEN** a mirror sends the command from `https://mirror.example.com/latest/app.tar.gz` to `../files/app.tar.gz`
- **THEN** the command downloads `https://mirror.example.com/files/app.tar.gz`

### Requirement: Download limits
IF a server sends no data for 30 seconds, or more bytes than the list of the release says, THEN the command SHALL end the download, SHALL name the file and the cause, and SHALL exit with 1.

#### Scenario: Silent server
- **WHEN** a server stops in the middle of an archive and keeps the connection open
- **THEN** the command ends after 30 seconds with exit code 1
