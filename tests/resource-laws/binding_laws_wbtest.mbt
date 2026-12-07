///|
fn fingerprint(text : String) -> @text.Fingerprint {
  @text.fingerprint(@text.document_text(text))
}

///|
fn ordered_paths(
  paths : Array[@resource.WorkspacePath],
) -> ReadOnlyArray[@resource.WorkspacePath] {
  paths.sort()
  ReadOnlyArray::from_array(paths)
}

///|
test "law: the last binding and its exclusions depend on event order, not input order" {
  @expect.for_all(
    (seed : (UInt32, UInt32)) => {
      let resource = resource_id(seed.0, 0)
      let first = workspace_path("docs/\{seed.0}/Guide.md")
      let second = workspace_path("docs/\{seed.0}/guide.md")
      let third = workspace_path("docs/\{seed.0}/copy.md")
      let logged = fingerprint("Guide \{seed.0}")
      let initial = binding(seed.0, 1, resource, first, logged, excluded=[
        second,
      ])
      let reattach = binding(seed.0, 2, resource, second, logged, excluded=[
        first, third, first,
      ])
      let events = permute([initial, reattach, initial, reattach], seed.1)
      let bindings = @resource.current_bindings(events)
      let current = bindings.get(resource).unwrap()
      let facts = @resource.BindingFacts(
        files=Map([(second, Present(logged))]),
        search=@resource.SearchResult(
          [(first, logged), (third, logged)],
          complete=true,
        ),
      )
      let resolved = @resource.resolve_bindings(bindings, facts)
      @expect.expect_all(s => {
        s.expect(current.last()).to_equal(reattach)
        s.expect(current.excluded()).to_equal(ordered_paths([first, third]))
        s
        .expect(resolved.get(resource))
        .to_equal(
          Some(
            @resource.Resolution::Bound(
              path=second,
              fingerprint=logged,
              pending=false,
            ),
          ),
        )
        s.expect(resolved.problems()).to_equal([])
      })
    },
    seed=0xa226_0007UL,
    count=48U,
    max_size=64U,
  )
}

///|
test "law: a present bound file takes precedence over search and ineligible relocations" {
  @expect.for_all(
    (seed : (UInt32, UInt32)) => {
      let resource = resource_id(seed.0, 0)
      let last = workspace_path("docs/\{seed.0}/guide.md")
      let moved = workspace_path("archive/\{seed.0}/guide.md")
      let excluded = workspace_path("archive/\{seed.0}/excluded.md")
      let copy = workspace_path("other/\{seed.0}/copy.md")
      let logged = fingerprint("Original \{seed.0}")
      let edited = fingerprint("Edited \{seed.1}")
      let bindings = @resource.current_bindings([
        binding(seed.0, 0, resource, last, logged, excluded=[excluded]),
      ])
      let check = (
        state : @resource.FileState,
        relocated_state : @resource.FileState,
        expected : @resource.Resolution,
        problems : ReadOnlyArray[@resource.Problem],
      ) => {
        let candidates : Array[(@resource.WorkspacePath, @resource.FileState)] = [
          (excluded, Present(logged)),
          (moved, relocated_state),
          (moved, relocated_state),
        ]
        let files = Map([(last, state)])
        let facts = @resource.BindingFacts(
          files~,
          relocated=Map([
            (resource, ReadOnlyArray::from_array(permute(candidates, seed.1))),
          ]),
          search=@resource.SearchResult([(copy, logged)], complete=false),
        )
        let result = @resource.resolve_bindings(bindings, facts)
        @expect.expect_all(s => {
          s.expect(@resource.needs_search(bindings, files)).to_equal(false)
          s.expect(result.get(resource)).to_equal(Some(expected))
          s.expect(result.problems()).to_equal(problems)
        })
      }
      check(
        Present(logged),
        Present(logged),
        Bound(path=last, fingerprint=logged, pending=false),
        [],
      )
      check(
        TooLarge,
        Present(logged),
        Bound(path=last, fingerprint=logged, pending=false),
        [DocumentTooLarge(resource~, path=last)],
      )
      check(
        Unreadable,
        Present(logged),
        Bound(path=last, fingerprint=logged, pending=false),
        [DocumentUnreadable(resource~, path=last)],
      )
      let ineligible : ReadOnlyArray[@resource.FileState] = [
        Missing,
        TooLarge,
        Unreadable,
      ]
      for state in ineligible {
        check(
          Present(edited),
          state,
          Bound(path=last, fingerprint=edited, pending=true),
          [],
        )
      }
      check(
        Present(edited),
        Present(logged),
        Detached(last=Some(last), candidates=ordered_paths([moved, last])),
        [],
      )
    },
    seed=0xa226_0008UL,
    count=48U,
    max_size=64U,
  )
}

///|
test "law: a missing path moves only to one eligible candidate from a complete search" {
  @expect.for_all(
    (seed : (UInt32, UInt32)) => {
      let resource = resource_id(seed.0, 0)
      let last = workspace_path("docs/\{seed.0}/Guide.md")
      let moved = workspace_path("docs/\{seed.0}/guide.md")
      let other = workspace_path("docs/\{seed.0}/other.md")
      let excluded = workspace_path("docs/\{seed.0}/excluded.md")
      let stale = workspace_path("docs/\{seed.0}/stale.md")
      // The same text with another extension is never a candidate.
      let other_extension = workspace_path("docs/\{seed.0}/guide.txt")
      let logged = fingerprint("Original \{seed.0}")
      let edited = fingerprint("Edited \{seed.1}")
      let bindings = @resource.current_bindings([
        binding(seed.0, 0, resource, last, logged, excluded=[excluded]),
      ])
      let cases : ReadOnlyArray[(Int32, Bool, @resource.FileState)] = [
        (0, true, Missing),
        (1, true, Present(logged)),
        (1, false, Present(logged)),
        (2, true, Present(logged)),
        (2, false, TooLarge),
        (0, true, Present(edited)),
      ]
      for (matches, complete, relocation) in cases {
        let search = [
          (excluded, logged),
          (stale, edited),
          (other_extension, logged),
        ]
        if matches >= 1 {
          search.push((moved, logged))
          search.push((moved, logged))
        }
        if matches == 2 {
          search.push((other, logged))
        }
        let relocations : Array[(@resource.WorkspacePath, @resource.FileState)] = [
          (moved, relocation),
          (excluded, Present(logged)),
          (other, TooLarge),
        ]
        let facts = @resource.BindingFacts(
          files=Map([]),
          relocated=Map([
            (resource, ReadOnlyArray::from_array(permute(relocations, seed.1))),
          ]),
          search=@resource.SearchResult(permute(search, seed.1), complete~),
        )
        let expected : @resource.Resolution = match
          (matches, complete, relocation) {
          (0, true, Present(value)) =>
            Bound(path=moved, fingerprint=value, pending=true)
          (1, true, _) => Bound(path=moved, fingerprint=logged, pending=true)
          (0, _, _) => Detached(last=Some(last), candidates=[])
          (1, _, _) => Detached(last=Some(last), candidates=[moved])
          _ =>
            Detached(last=Some(last), candidates=ordered_paths([moved, other]))
        }
        let problems : ReadOnlyArray[@resource.Problem] = if complete {
          []
        } else {
          [SearchIncomplete(resource~)]
        }
        let result = @resource.resolve_bindings(bindings, facts)
        @expect.expect_all(s => {
          s.expect(@resource.needs_search(bindings, Map([]))).to_equal(true)
          s.expect(result.get(resource)).to_equal(Some(expected))
          s.expect(result.problems()).to_equal(problems)
        })
      }
    },
    seed=0xa226_0009UL,
    count=48U,
    max_size=64U,
  )
}

///|
test "law: the smallest resource at a shared path is selected and all remain bound" {
  @expect.for_all(
    (seed : (UInt32, UInt32)) => {
      let path = workspace_path("docs/\{seed.0}/shared.md")
      let fingerprint = fingerprint("Shared \{seed.0}")
      let resources = Array::makei(pick(seed.1, 5) + 2, i => {
        resource_id(seed.0, i)
      })
      let events = resources.mapi((i, resource) => {
        binding(seed.0, i, resource, path, fingerprint)
      })
      let bindings = @resource.current_bindings(permute(events, seed.1))
      let resolved = @resource.resolve_bindings(
        bindings,
        @resource.BindingFacts(files=Map([(path, Present(fingerprint))])),
      )
      @expect.expect_all(s => {
        s
        .expect(@resource.resource_at(resolved, path))
        .to_equal(Some(resources[0]))
        for resource in resources {
          s
          .expect(resolved.get(resource))
          .to_equal(
            Some(
              @resource.Resolution::Bound(path~, fingerprint~, pending=false),
            ),
          )
        }
      })
    },
    seed=0xa226_000aUL,
    count=48U,
    max_size=64U,
  )
}
