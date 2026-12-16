///|
test "confirming a repository setup preserves its target and selected additions" {
  @expect.for_all(
    (bits : UInt32) => {
      let options : @app.RepositoryOptions = {
        product: (bits & 1) == 0,
        knowledge: (bits & 2) == 0,
        workflow: (bits & 4) != 0,
      }
      let args = []
      if !options.product {
        args.push("--no-product")
      }
      if !options.knowledge {
        args.push("--no-knowledge")
      }
      if options.workflow {
        args.push("--workflow")
      }
      let name = "sample-\{bits}"
      let (flag, target) : (String, @app.RepositoryTarget) = if (bits & 8) == 0 {
        ("--starter", Starter(name))
      } else {
        ("--existing", Existing(name))
      }
      let preview = @request.Request::parse(Setup, [flag, name, ..args])
      let digest = "review-\{bits}"
      let confirm = @request.Request::parse(
        Setup,
        ["--confirm", digest, ..args, "\{flag}=\{name}"],
      )
      let instance : @request.InstanceRequest = {
        instance: None,
        format: Text,
      }
      @expect.expect_all(s => {
        s
        .expect(preview)
        .to_equal(RepositorySetup(target, options, Preview, instance))
        s
        .expect(confirm)
        .to_equal(RepositorySetup(target, options, Confirm(digest), instance))
      })
    },
    count=128,
    max_size=40,
    max_shrinks=80,
    seed=0xa2e4_7071UL,
  )
}
