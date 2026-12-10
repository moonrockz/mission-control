---
title: Kit
---

## Before you start

This tutorial runs on Linux, macOS and Windows.

## Steps

```shell
mkdir extension
```

```shell norun stand-in=kit-typescript:extension/kit
git clone --depth 1 --branch "v0.13.0" https://github.com/moonrockz/mission-control.git mission-control-src
cp -R mission-control-src/kits/typescript/kit extension/kit
```

```powershell norun
git clone --depth 1 --branch "v0.13.0" https://github.com/moonrockz/mission-control.git mission-control-src
Copy-Item -Recurse mission-control-src/kits/typescript/kit extension/kit
```
