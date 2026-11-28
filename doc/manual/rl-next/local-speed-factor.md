---
synopsis: Configurable local build scheduling weight
packages: [nix]
---

The `local-speed-factor` setting lets local builds participate in load-aware
scheduling alongside remote builders. A positive value ranks eligible builders
by `(running builds + 1) / speed factor`, preferring local execution on ties.
The default value, `0`, keeps remote-first scheduling. The local factor is a
non-negative integer; remote factors may be fractional. An explicitly overridden
`build-hook` is rejected when the local factor is positive.

For example, `max-jobs = 8` and `local-speed-factor = 8` prefer local execution
until all eight local slots are occupied when remote speed factors are at most
`1`. Unsupported platforms or required system features can still use remote
builders. Local load is measured within the current scheduler, not across all
processes on the machine. Local load includes pending local builds while they
wait to start. Remote slot locks are shared by schedulers using the same local
state directory, not globally across clients of a remote builder.

Configure `local-speed-factor = 8` in the daemon's `nix.conf` to apply the
policy to its builds. Untrusted clients cannot override this setting.
For trusted clients or builds without a daemon, it can also be supplied per invocation:

```console
$ NIX_CONFIG='local-speed-factor = 8' nix build
```
