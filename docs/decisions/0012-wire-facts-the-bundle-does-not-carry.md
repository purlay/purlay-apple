# 0012. Wire facts the contract bundle does not carry, kept in one table each

Status: accepted, 2026-12-19

**Context.** ADR 0004 makes the server's contract bundle the only source of wire facts; the generator never takes one by
hand. Moving to server 0.16.0 met two facts the bundle does not hold:
- Since when a field is required. `ProjectStatus.wipLimit` and `wipMode` are required in 0.16.0, but a server from 0.5.0 up
  (`CompatibleContracts.minimumServer`) sends neither; decoded as required, every older server's projects would fail to read.
- The server's named contrast exceptions (`packages/tokens/exceptions.json`, D-401). The bundle's `pairs.json` lists every
  pair with its floor, but the exceptions that excuse some pairs in some themes stay in the server repository, so the
  tokens test refused pairs the server accepts.

**Decision.** Each fact lives in exactly one table here, named for what it stands in for, until the bundle carries it:
- `Emitter.requiredSince` (`Tools/PurlayGen`): a required field and the value an older server's silence means. The emitted
  decoder reads the field when present and the value otherwise. A pair's `tier: "surface"` is carried from `pairs.json`.
- The exact exception sites (foreground, background, theme) in `Tests/PurlayTokensTests`, with the server's ids.

**Consequences.** A server release that changes either needs the table changed by hand; a contract move checks both
(`docs/development/contract.md`). The real fix is upstream: the bundle should state since which server version each
field is required, and ship the named exceptions beside `pairs.json`; when it does, both tables go and the generator reads
them.
