///|
/// Build using the released shared host and Mission Control's fence providers.
async fn build(
  root : String,
  config : String,
  out : String,
  main_build~ : Bool = false,
) -> Array[@model.Problem] {
  let releases = check_source_policy(root, config, main_build)
  let settings = @host.configuration(config)
  let warnings = @host.build(
    root,
    config,
    out,
    providers=@providers.registry(),
    main_build~,
  )
  if releases is Some(source) {
    write_releases(source, out, settings)
  }
  finish_site_links(
    out,
    @policy.BasePath(settings.base_path),
    releases=releases is Some(_),
  )
  let problems = @host.check(out, settings.base_path)
  guard problems.is_empty() else { raise @model.Invalid(problems) }
  warnings
}
