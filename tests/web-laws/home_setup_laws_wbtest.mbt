///|
/// A visit to Setup must not consume a decision, even while its first read
/// is in flight. Exercise both pointer and keyboard entry and return paths.
test "law: Setup preserves the selected review, revision, draft and focus on return" {
  @expect.for_all(count=48U, max_size=12U, seed=2026121701UL, (
    seed : ReviewLawSeed,
  ) => {
    let (start, _, _) = law_review_model()
    let draft = "Unsent decision \{seed.s}"
    let (review, _) = @state.step(start, ReviewDraftChanged(draft))
    let entry : @state.Msg = if seed.s % 2UL == 0UL {
      HomeSubTabMoved(Setup)
    } else {
      ActionChosen(SetHomeView(Setup))
    }
    let (opened, effects) = @state.step(review, entry)
    assert_eq(opened.home_view, @state.HomeView::Setup)
    if entry is HomeSubTabMoved(_) {
      assert_true(effects.contains(Focus(HomeSubTab(Setup))))
    }
    let leave : @state.Msg = if seed.s % 4UL < 2UL {
      SetupChanged(Close)
    } else {
      ActionChosen(NavigateBack)
    }
    let (back, focus) = @state.step(opened, leave)
    @expect.expect_all(s => {
      s.expect(back.home_view).to_equal(MyReviews)
      s.expect(back.selected_review).to_equal(review.selected_review)
      s.expect(back.selected_review_revision).to_equal(Some("v3"))
      s.expect(back.review_draft_note).to_equal(draft)
      s.expect(back.approval_view_open).to_be_true()
      s.expect(back.pending_review_count()).to_equal(1)
      s.expect(focus.contains(Focus(HomeSubTab(MyReviews)))).to_be_true()
    })
  })
}

///|
test "law: Setup and repository cancellation leave Today scope and selected work intact" {
  @expect.for_all(count=48U, max_size=12U, seed=2026121702UL, (
    seed : ReviewLawSeed,
  ) => {
    let (start, project, _) = law_review_model()
    let (today, _) = @state.step(start, HomeSubTabMoved(Today))
    let scope = if seed.s % 2UL == 0UL { Some(project) } else { None }
    let (scoped, _) = @state.step(today, TodayProjectChosen(scope))
    let key : @state.TodayKey = Work(GitHub, "change-\{seed.s}")
    let (work, _) = @state.step(scoped, TodayActionChosen(key))
    let (setup, _) = @state.step(work, HomeSubTabMoved(Setup))
    let (repo, _) = @state.step(
      setup,
      RepositoryChanged(Begin(Starter("demo"), "source")),
    )
    assert_true(repo.repository is Some(_))
    let (cancelled, _) = @state.step(repo, RepositoryChanged(Cancel))
    let (back, fx) = @state.step(cancelled, SetupChanged(Close))
    @expect.expect_all(s => {
      s.expect(cancelled.home_view).to_equal(Setup)
      s.expect(cancelled.repository).to_equal(None)
      s.expect(back.home_view).to_equal(Today)
      s.expect(back.today_project).to_equal(scope)
      s.expect(back.today_selection).to_equal(Some(key))
      s.expect(fx.contains(Focus(HomeSubTab(Today)))).to_be_true()
    })
  })
}
