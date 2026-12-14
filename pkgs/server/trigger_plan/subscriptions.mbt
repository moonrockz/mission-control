///|
/// Rules share a cursor only when their filters, start boundaries and
/// sampling inputs agree. Change kinds are selected after a file scan.
#derive(Eq)
priv enum Channel {
  Stream(Int64)
  Delivery
  Checks
  Files(@sources.Filter)
  After(@workflows.TriggerDuration, @workflows.TriggerCondition)
  Calendar(@workflows.TriggerSchedule)
}

///|
fn file_root(files : @workflows.TriggerFiles) -> @sources.Root {
  match files.root.to_string() {
    "worktree" => Worktree
    name => External(name)
  }
}

///|
fn channel(
  source : @workflows.TriggerSource,
  first : Int64,
) -> Channel raise @sources.SourceError {
  match source {
    RunStarted
    | RunStageEntered(_)
    | RunStepRecorded(_)
    | RunBlocked
    | RunCompleted
    | RunCancelled => Stream(first)
    RunHealthChanged(_) | RunBudgetExceeded(_) => Delivery
    PrChecksChanged(_) => Checks
    FilesystemChanged(files) =>
      Files(
        @sources.Filter(
          file_root(files),
          files.patterns.map(p => p.to_string()),
          files.exclude.map(p => p.to_string()),
          match files.debounce {
            Some(value) => value.millis()
            None => 0L
          },
        ),
      )
    TimeElapsed(duration, condition) => After(duration, condition)
    TimeSchedule(schedule) => Calendar(schedule)
  }
}

///|
fn iso_day(day : @workflows.TriggerWeekday) -> Int32 {
  match day {
    Monday => 1
    Tuesday => 2
    Wednesday => 3
    Thursday => 4
    Friday => 5
    Saturday => 6
    Sunday => 7
  }
}

///|
fn Channel::source(
  self : Channel,
  branch : @app.LineName?,
  zones : ReadOnlyArray[@sources.Zone],
) -> @sources.Source raise @sources.SourceError {
  match self {
    Stream(first) => Stream(first)
    Delivery => {
      guard branch is Some(line) else { raise MissingIdentity }
      Delivery(line)
    }
    Checks => {
      guard branch is Some(line) else { raise MissingIdentity }
      PullRequest(line)
    }
    Files(filter) => Files(filter)
    After(delay, _) => After(@sources.Delay(delay.millis()))
    Calendar(schedule) => {
      let time = schedule.time.to_string()
      let hour = @string.parse_int(time[:2]) catch {
        _ => raise InvalidSchedule
      }
      let minute = @string.parse_int(time[3:]) catch {
        _ => raise InvalidSchedule
      }
      Calendar(
        @sources.Schedule(
          hour,
          minute,
          schedule.weekdays.map(iso_day),
          schedule.zone.to_string(),
          zones~,
        ),
      )
    }
  }
}

///|
/// A pinned recipient and its first eligible event and calendar instant.
pub struct Target {
  generation : Int64
  active : Bool
  recipient : @sources.Recipient
  rule : @workflows.Trigger
  first : Int64
  since : @app.UnixMillis
}

///|
/// Check both identity components before testing the event arguments.
pub fn Target::matches(
  self : Target,
  recipient : @sources.Recipient,
  event : @sources.Event,
) -> Bool {
  self.recipient == recipient && selects(self.rule.source, event)
}

///|
/// Resolve the declaration from the journal. Never read the current pack.
pub fn Target::Target(
  stored : @execution.Rule,
  first : Int64,
  since : @app.UnixMillis,
  generation~ : Int64 = 1L,
  active~ : Bool = true,
) -> Target raise @execution.ExecutionError {
  guard stored.canonical is Some(text) && first >= 1L else {
    raise MalformedRecord
  }
  let rule = @workflows.Trigger::parse(text) catch {
    _ => raise MalformedRecord
  }
  guard rule.enabled && rule.revision().to_string() == stored.revision.text else {
    raise MalformedRecord
  }
  let recipient = @sources.Recipient(stored.id.text, stored.revision.text) catch {
    _ => raise InvalidRecipient
  }
  { recipient, rule, first, since, generation, active, }
}

///|
priv struct Group {
  channel : Channel
  since : @app.UnixMillis
  members : Array[Target]
}

///|
/// Report unavailable subscriptions independently of the healthy ones.
pub struct Plan {
  subscriptions : ReadOnlyArray[@sources.Subscription]
  unavailable : ReadOnlyArray[(@sources.Recipient, @sources.SourceError)]
}

///|
pub fn Plan::Plan(
  project : @app.ProjectId,
  run : @app.LiveRunId,
  branch : @app.LineName?,
  targets : ReadOnlyArray[Target],
  zones~ : ReadOnlyArray[@sources.Zone] = [],
) -> Plan {
  let groups : Array[Group] = []
  let unavailable = []
  for target in targets {
    let key = channel(target.rule.source, target.first) catch {
      err => {
        unavailable.push((target.recipient, err))
        continue
      }
    }
    let group = groups
      .iter()
      .filter(g => {
        g.channel == key &&
        g.since == target.since &&
        g.members[0].generation == target.generation
      })
      .next()
    match group {
      Some(g) => g.members.push(target)
      None =>
        groups.push({ channel: key, since: target.since, members: [target], })
    }
  }
  let subscriptions = []
  for group in groups {
    if !group.members.iter().any(m => m.active) {
      continue
    }
    let members = ReadOnlyArray::from_array(group.members)
    let subscription = @sources.Subscription(
      project,
      run,
      group.channel.source(branch, zones),
      members.map(m => m.recipient),
      group.since,
      generation=members[0].generation,
      active=recipient => {
        members.iter().any(m => m.active && m.recipient == recipient)
      },
      select=(recipient, event) => {
        members.iter().any(m => m.matches(recipient, event))
      },
    ) catch {
      err => {
        for item in members {
          unavailable.push((item.recipient, err))
        }
        continue
      }
    }
    subscriptions.push(subscription)
  }
  {
    subscriptions: ReadOnlyArray::from_array(subscriptions),
    unavailable: ReadOnlyArray::from_array(unavailable),
  }
}
