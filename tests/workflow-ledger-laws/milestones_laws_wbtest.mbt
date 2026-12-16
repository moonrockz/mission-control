// Laws of the milestones in the ledger (`add-planning-concepts`, design DOC-2,
// LED-1 and LED-2).

///|
/// Texts for the identifier of a milestone, with the answer of the rule.
let milestone_id_texts : ReadOnlyArray[(String, Bool)] = [
  ("traceable-intake", true),
  ("a", true),
  ("7", true),
  ("Beta_2", true),
  ("a-", true),
  ("a--b__c", true),
  ("a".repeat(64), true),
  ("a".repeat(65), false),
  ("", false),
  (" ", false),
  ("-a", false),
  ("_a", false),
  ("a b", false),
  (" a", false),
  ("a ", false),
  ("a.b", false),
  ("a:b", false),
  ("a/b", false),
  ("a\nb", false),
  ("zażółć", false),
  ("é", false),
  ("１", false),
  ("😀", false),
]

///|
/// The answer of the document, of the wire and of the ledger for one text.
fn milestone_id_answers(text : String) -> (Bool, Bool, Bool) {
  let wire = try @app.WireMilestoneId(text) catch {
    _ => false
  } noraise {
    id => id.to_string() == text
  }
  let ledger = try @workflow_ledger.MilestoneId(text) catch {
    _ => false
  } noraise {
    id => id.as_str() == text
  }
  let document = @planning.PlanningId::parse(text)
    .map(id => id.to_string() == text)
    .unwrap_or(false)
  (document, wire, ledger)
}

///|
test "the document, the wire and the ledger accept the same milestone ids" {
  @expect.expect_all(s => {
    for row in milestone_id_texts {
      let (text, valid) = row
      s.expect(milestone_id_answers(text)).to_equal((valid, valid, valid))
    }
  })
}

///|
test "law: the document, the wire and the ledger agree on each generated id" {
  let parts : ReadOnlyArray[String] = [
    "a", "Z", "0", "9", "-", "_", ".", ":", "/", " ", "é", "@", "[", "`", "{",
  ]
  @expect.for_all((seeds : Seeds) => {
    let dice = Dice(seeds.a)
    let text = StringBuilder()
    for _ in 0..<dice.roll(6) {
      text.write_string(dice.pick(parts))
    }
    let (document, wire, ledger) = milestone_id_answers(text.to_string())
    @expect.expect(wire).to_equal(document)
    @expect.expect(ledger).to_equal(document)
  })
}

///|
test "law: the order of published links and removals does not change the work of a milestone" {
  @expect.for_all((seeds : Seeds) => {
    let dice = Dice(seeds.a)
    let project = try! @app.ProjectId("urn:mc:proj:search-11223344")
    let beta : @workflow_ledger.LedgerEntityRef = Milestone(
      project~,
      milestone_id=gen_milestone_id(dice),
    )
    let provenance = gen_provenance(dice)
    let ordered : Array[@workflow_ledger.LedgerLinkEvent] = []
    let expected : Array[String] = []
    for i in 0..<(dice.roll(5) + 1) {
      let link_id = try! @workflow_ledger.LinkId("l-\{i}")
      let work = "bead-\{i}"
      ordered.push(
        LinkAdded(
          fact_id=try! @workflow_ledger.FactId("a-\{i}"),
          link_id~,
          from_ref=WorkItem(
            project~,
            work_item_id=try! @workflow_ledger.WorkItemKey(work),
          ),
          to_ref=beta,
          relation=ContributesTo,
          provenance~,
        ),
      )
      if dice.roll(2) == 0 {
        ordered.push(
          LinkRemoved(
            fact_id=try! @workflow_ledger.FactId("r-\{i}"),
            link_id~,
            provenance~,
          ),
        )
      } else {
        expected.push("work:\{work}")
      }
    }
    // A person can select the facts for a publication in each order.
    for i = ordered.length() - 1; i > 0; i = i - 1 {
      ordered.swap(i, dice.roll(i + 1))
    }
    let mut state = @workflow_ledger.LedgerLinkState::initial(project)
    for i, event in ordered {
      state = state.apply_event(i.to_int64() + 1L, event)
    }
    let found = state.contributing_work([beta])[0].work_items
      .iter()
      .map(item => item.display())
      .collect()
    found.sort()
    @expect.expect(found).to_equal(expected)
  })
}
