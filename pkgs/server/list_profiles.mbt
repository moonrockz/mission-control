// The shell of `list_profiles` (design ACC-1): it answers the profile
// sources of `@core` at the same time and keeps the reply for 5 minutes.

///|
/// How long the server keeps the reply of `list_profiles`: 5 minutes, in
/// milliseconds.
pub let profiles_cache_millis : Int64 = 5L * 60_000L

///|
/// Gives the profiles of the person who uses this computer (design ACC-1),
/// from the sources `GitHub`, `Git` and `Local` at the same time. The server
/// keeps the reply for 5 minutes. A source that fails gives no profile.
async fn App::list_profiles(self : App) -> @app.Profiles noraise {
  let now = (self.now)()
  if self.profiles_cache is Some((read_at, profiles)) {
    let age = now.to_int64() - read_at.to_int64()
    if age >= 0L && age < profiles_cache_millis {
      return profiles
    }
  }
  let platform = self.host_env.platform
  let folder = @core.FolderPath::FolderPath(self.folder.path(), platform) catch {
    _ => return @app.Profiles::none()
  }
  let sources : Array[&@core.ProfileSource] = [
    @core.GitHubProfileSource::{ github: self.github, folder, },
    @core.GitProfileSource::{ folder, },
    @core.LocalProfileSource::{
      user: @core.local_user(platform, self.host_env.env_vars[:]),
    },
  ]
  let gate = Gate(max_tools_at_a_time)
  let found = @async.with_task_group(group => {
    let tasks = sources.map(source => {
      group.spawn(() => gate.answer(source.profile(), self.machine))
    })
    let found = []
    for task in tasks {
      found.push(task.wait())
    }
    found
  }) catch {
    _ => []
  }
  let profiles = @core.fold_profiles(found[:])
  self.profiles_cache = Some((now, profiles))
  profiles
}
