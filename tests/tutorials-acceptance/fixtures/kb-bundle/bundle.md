---
title: Bundle
---

## Before you start

This tutorial runs on Linux, macOS and Windows.

## Steps

```shell
mkdir notes
cd notes
mkdir docs
mkdir docs/decisions
```

```markdown file=docs/index.md
---
okf_version: "0.3"
title: Design
description: Decisions of the team
---
* [Use YAML](/decisions/0001.md) - Use YAML for the configuration
```

```markdown file=docs/decisions/0001.md
---
type: Decision
title: Use YAML
description: Use YAML for the configuration
---
See [the intent](/intents/0009.md).
```

```shell
mission-control kb validate docs
```

```text stdout
docs/decisions/0001.md:6: warn link-broken: the link to `/intents/0009.md` does not resolve
0 errors, 1 warnings, 0 info in 2 documents: the check passes
```
