///|
/// Keep source identity and shrink only the seeds that generate the graph.
test "Project association expansion is idempotent, path local and portable" {
  @expect.for_all(
    (seeds : Seeds) => {
      let dice = Dice(seeds.a ^ seeds.b ^ seeds.c)
      let target : @app.WorkspaceRef = {
        project: @app.ProjectId("urn:mc:proj:p-\{seeds.a}"),
        workspace: @app.WorkspaceId("urn:mc:ws:w-\{seeds.b}"),
      }
      fn item(path : String) -> @app.SetupProduct {
        {
          name: "Equal",
          source: Some({ target, bundle: "kb", document: path, }),
        }
      }
      let suite = item("/suite.md")
      let plugin = item("/component.md")
      let count = 1 + dice.roll(8)
      let leaves = Array::makei(count, i => item("/leaf-\{i}.md"))
      let nodes : Array[@app.AssociationNode] = leaves.map(p => {
        item: p,
        kind: Product,
        targets: [],
        revision: "",
        problems: [],
      })
      let loopback : @app.AssociationNode = {
        item: suite,
        kind: Suite,
        targets: ReadOnlyArray::from_array([suite, ..leaves, leaves[0]]),
        revision: "",
        problems: [],
      }
      nodes.push(loopback)
      nodes.push({
        ..loopback,
        item: plugin,
        kind: Component,
        targets: [suite],
      })
      let graph : @app.AssociationCatalog = {
        ..@app.AssociationCatalog::empty(),
        nodes: ReadOnlyArray::from_array(nodes),
      }
      let selected : ReadOnlyArray[@app.SetupProduct] = [
        suite,
        plugin,
        leaves[0],
      ]
      let result = graph.resolve(selected)
      let review : @app.SetupAction = ConfirmLinks({
        target,
        selected,
        before: [],
        catalog: graph,
      })
      let decoded : @app.SetupAction = @json.from_json(
        @json.parse(ToJson::to_json(review).stringify()),
      )
      @expect.expect_all(s => {
        s.expect(result.products.length()).to_equal(count)
        s
        .expect(result.paths.filter(p => p.problem is Some(_)).length())
        .to_equal(2)
        s
        .expect(result.paths.filter(p => p.problem is None).length())
        .to_equal(count * 2 + 1)
        s
        .expect(graph.resolve([suite, plugin, leaves[0], suite]))
        .to_equal(result)
        s
        .expect(graph.resolve(result.products).products)
        .to_equal(result.products)
        s.expect(decoded).to_equal(review)
      })
    },
    count=65U,
    max_size=18U,
    seed=0x94135UL,
  )
}
