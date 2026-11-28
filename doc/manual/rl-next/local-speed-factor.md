---
synopsis: Configurable local build scheduling weight
packages: [nix]
---

The `local-speed-factor` setting lets local builds participate in load-aware
scheduling alongside remote builders. A positive value ranks eligible builders
by `(running builds + 1) / speed factor`, preferring local execution on ties.
The default value, `0`, keeps remote-first scheduling.

For example, `max-jobs = 8` and `local-speed-factor = 8` prefer local execution
until all eight local slots are occupied when remote speed factors are at most
`1`. Unsupported platforms or required system features can still use remote
builders. Local load is measured within the current scheduler, not across all
processes on the machine.

The setting can also be supplied per invocation:

```console
$ NIX_CONFIG='local-speed-factor = 8' nix build
```
