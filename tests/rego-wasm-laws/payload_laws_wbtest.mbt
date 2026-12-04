///|
/// Choices for a definition. It does not have to be a valid policy, because the
/// payload does not check that.
fn Chooser::definition(self : Chooser) -> @policy.ModuleDefinition raise {
  @policy.ModuleDefinition(
    sources=Array::makei(self.below(4), _ => self.string()),
    entrypoints=Array::makei(self.below(4), index => {
      let name = self.string().replace_all(old="/", new="_")
      @policy.Entrypoint("\{name}\{index}/p")
    }),
    host_builtins=Array::makei(self.below(4), index => {
      @policy.HostSignature(
        @builtins.BuiltinName("host.f\{index}"),
        @policy.HostArity(self.below(5)),
      )
    }),
    step_budget=@vm.StepBudget([1, 100, 10_000_000, 2147483647][self.below(4)]),
  )
}

///|
test "law: each definition is equal after a write and a read of its payload" {
  @expect.for_all(count=150, max_size=24, max_shrinks=60, seed=20261207, (
    choices : Choices,
  ) => {
    let definition = choices.chooser().definition()
    let payload = @bundle.encode_payload(definition)
    @expect.expect_all(s => {
      s.expect(@bundle.decode_payload(payload)).to_equal(definition)
      s.expect(@bundle.payload_length(payload)).to_equal(payload.length())
    })
  })
}
