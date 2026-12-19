///|
test "law: milestone creation replies preserve reviewed text across JSON" {
  @expect.for_all(
    (text : String) => {
      let fields : @app.GitHubMilestoneFields = {
        title: text,
        description: text,
        due: "2028-02-29",
      }
      let replies : Array[@app.GitHubMilestoneReply] = [
        Draft(fields),
        Review({
          repository: "acme/billing",
          login: "alex",
          fields,
          confirmation: text,
        }),
        Refused(text),
        Uncertain(text),
        Created(text),
      ]
      for reply in replies {
        let read : @app.GitHubMilestoneReply = @json.from_json(
          @json.parse(reply.to_json().stringify()),
        ) catch {
          err => fail("Reply did not decode: \{err}")
        }
        @expect.expect(read, label="creation reply").to_equal(reply)
      }
    },
    count=120,
    max_size=40,
    max_shrinks=100,
    seed=4191,
  )
}
