// Pure four-target loader for trust-tiered `[agents]` configuration driven by
// `ConfigFiles`, mirroring `mounts.mbt`.

///|
async fn run_agents_config_inquiry(
  files : &ConfigFiles,
  platform : @config.Platform,
  inquiry : @core.Inquiry[@core.AgentsConfigResult],
) -> @core.AgentsConfigResult noraise {
  let mut step = inquiry
  for _ in 0..<4096 {
    match step {
      Done(result) => return result
      ReadFile(path, next) | ReadFileUpTo(path, _, next) => {
        let ftp : @config.FileTreePath? = Some(
          @config.FileTreePath::from_native(path.to_string(), platform),
        ) catch {
          _ => None
        }
        let answer : @core.FileText = match ftp {
          None => Missing
          Some(tree_path) =>
            match files.read(tree_path) {
              None => Missing
              Some(text) =>
                if text.length() * 4 > max_mount_config_bytes &&
                  @utf8.encode(text).length() > max_mount_config_bytes {
                  TooLarge
                } else {
                  Found(text)
                }
            }
        }
        step = next(answer)
      }
      Names(path, next) => {
        let ftp : @config.FileTreePath? = Some(
          @config.FileTreePath::from_native(path.to_string(), platform),
        ) catch {
          _ => None
        }
        let listing : @core.Listing = match ftp {
          None => Missing
          Some(tree_path) =>
            match files.list(tree_path) {
              None => Missing
              Some(entries) =>
                Entries(
                  ReadOnlyArray::from_iter(entries.iter().map(e => e.name)),
                )
            }
        }
        step = next(listing)
      }
      Look(_, next) => step = next(Missing)
      RealPath(path, next) => step = next(Resolved(path))
      Run(_, next) => step = next(NotInstalled)
    }
  }
  {
    trusted: @core.AgentsTrustedConfig::default(),
    advisory: @core.AgentsAdvisoryConfig::empty(),
    diagnostics: [],
    problems: [],
  }
}

///|
/// Loads `[agents]` configuration across isolated trust layers for `place`.
pub async fn load_agents_config(
  files : &ConfigFiles,
  place : SearchPlace,
) -> @core.AgentsConfigResult noraise {
  let path_platform = place.path_platform()
  let cfg_platform : @config.Platform = match path_platform {
    Linux => Linux
    MacOs => MacOs
    Windows => Windows
  }
  let host_env : @core.HostEnv = {
    platform: path_platform,
    system_config_dir: None,
    user_config_dir: None,
    env_vars: ReadOnlyArray::from_iter(place.env_vars.iter()),
  }
  run_agents_config_inquiry(
    files,
    cfg_platform,
    @core.load_agents_config(place.working_dir, host_env),
  )
}
