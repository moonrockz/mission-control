import moonrockz.factory.Automation

object MissionControl extends Automation:
  val lint = replace("lint", imported("lint:yaml"), imported("lint:moonbit"))
  val verify = taskGroup("verify", lint, imported("validate"))
