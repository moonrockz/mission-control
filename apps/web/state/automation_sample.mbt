///|
#derive(Eq, Debug)
pub(all) enum ExampleField {
  EventKind
  CurrentStage
  CurrentStep
  CurrentHealth
  BeforeHealth
  RootAlias
  RelativePath
  PreviousPath
}

///|
#derive(Eq, Debug)
pub struct SimulationInput {
  priv values : ReadOnlyArray[(ExampleField, String)]
}

///|
fn SimulationInput::initial() -> SimulationInput {
  {
    values: [
      (EventKind, "CommitBudget"),
      (CurrentStage, "review"),
      (RootAlias, "worktree"),
      (BeforeHealth, "OnPlan"),
    ],
  }
}

///|
pub fn SimulationInput::value(
  self : SimulationInput,
  key : ExampleField,
) -> String {
  self.values.iter().find_first(p => p.0 == key).map(p => p.1).unwrap_or("")
}

///|
fn SimulationInput::change(
  self : SimulationInput,
  key : ExampleField,
  text : String,
) -> SimulationInput {
  let values = self.values.iter().filter(p => p.0 != key).collect()
  values.push((key, text))
  { values: ReadOnlyArray::from_array(values), }
}

///|
fn example_health(text : String) -> @app.RunHealth? {
  match text {
    "OnPlan" => Some(OnPlan)
    "OffPlan" => Some(OffPlan)
    "Drifting" => Some(Drifting)
    "Stuck" => Some(Stuck)
    "Idle" => Some(Idle)
    _ => None
  }
}

///|
fn SimulationInput::sample(
  self : SimulationInput,
) -> Result[@app.TriggerSample, String] {
  let stage = @app.WireStageId(self.value(CurrentStage)) catch {
    _ => return Err("Enter the current stage ID.")
  }
  let step = if self.value(CurrentStep).is_empty() {
    None
  } else {
    let value = @app.WireStepId(self.value(CurrentStep)) catch {
      _ => return Err("Check the step ID.")
    }
    Some(value)
  }
  let health = example_health(self.value(CurrentHealth))
  let event : @app.TriggerExample = match self.value(EventKind) {
    "Started" => Started
    "Blocked" => Blocked
    "Completed" => Completed
    "Cancelled" => Cancelled
    "CommitBudget" => CommitBudget
    "LineBudget" => LineBudget
    "Stage" => Stage(stage)
    "Step" => {
      guard step is Some(id) else { return Err("Enter the recorded step ID.") }
      Step(id)
    }
    "Health" => {
      guard health is Some(after) &&
        example_health(self.value(BeforeHealth)) is Some(before) &&
        before != after else {
        return Err("Choose different previous and current health values.")
      }
      Health(before, after)
    }
    "Added" | "Modified" | "Deleted" | "Renamed" as change => {
      let root = @app.TriggerKey(self.value(RootAlias)) catch {
        _ => return Err("Enter an approved root.")
      }
      let path = self.value(RelativePath)
      guard !path.trim().is_empty() else {
        return Err("Enter a relative file path.")
      }
      match change {
        "Added" => Added(root, path)
        "Modified" => Modified(root, path)
        "Deleted" => Deleted(root, path)
        _ => {
          guard !self.value(PreviousPath).trim().is_empty() else {
            return Err("Enter the previous file path.")
          }
          Renamed(root, self.value(PreviousPath), path)
        }
      }
    }
    _ => return Err("Choose a sample event.")
  }
  Ok({ stage, step, health, event, })
}
