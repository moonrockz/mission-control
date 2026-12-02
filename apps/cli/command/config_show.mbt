///|
/// The merged configuration for the host.
async fn load_config(host : Host) -> @config.Config raise @config.ConfigError {
  let builder = match host.platform {
    Some(platform) =>
      @settings.config_builder(
        host.working_dir,
        env_vars=host.env_vars,
        platform~,
      )
    None => @settings.config_builder(host.working_dir, env_vars=host.env_vars)
  }
  @settings.load_config(host.store, builder)
}

///|
/// `config show`: each setting of the merged configuration with its value and
/// the file or variable that set it.
async fn config_show(host : Host, format : @request.OutputFormat) -> Outcome {
  let out = Writer::new(format)
  let config = load_config(host) catch {
    e =>
      return out.fail("cannot read the configuration: \{@debug.to_string(e)}")
  }
  for entry in config.provenance() {
    let (path, origins) = entry
    let key = path.to_string()
    let wrapped = Some(@config.get_json(config, key)) catch { _ => None }
    let value = match wrapped {
      Some(Object(fields)) => fields.get("value").unwrap_or(Json::null())
      _ => Json::null()
    }
    let origin = match origins {
      [] => ""
      list => {
        let last = list[list.length() - 1]
        last.location.unwrap_or(last.source)
      }
    }
    out.record(
      Setting({ key, value, origin, }),
      "\{key} = \{value.stringify()}  (\{origin})",
    )
  }
  out.done(ExitCode::success())
}
