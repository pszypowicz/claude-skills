---
name: ampio
description: Use when working with an Ampio smart home installation (M-SERV server, CAN modules, Ampio Designer) - probing its MQTT broker, reading object states, sending /api commands, explaining what a verb does on the wire, or reviewing the logic programmed in Ampio Designer (module conditions, linked conditions, integrations such as URL, shell and push actions fired by CAN events, and scenes) to explain the architecture, find conflicts or dead rules, and propose fixes. Also use when someone wants a button, light, blind or sensor of such a home to behave differently, for example "make button 3 toggle the light", "hold it to switch everything off" or "light on motion when it is dark", or wants to undo such a change. Read it before any MQTT publish or rule change, because both move real devices.
---

# Ampio installations

An Ampio installation is a set of CAN bus modules with an M-SERV server on
the same bus. The M-SERV runs an MQTT broker, serves the Ampio Designer web
app at its own root, and keeps the object catalog, the scenes and the
integrations. A read sends no command. A command moves a physical device in a
lived-in home. `logic analyze` and `logic snapshot` send no command either,
but they make the M-SERV raise bus event 254, and a condition can hear it.
`logic apply` and `logic restore` change the rules of the home when they get
`--confirm`.

## Site skill first

This skill holds nothing about a particular installation, such as its host,
its accounts, its object ids, or which devices may be commanded. If a site
skill for this installation is loaded, follow its target list. If none is
loaded, ask the user before every command, and name the object and the
physical effect you expect.

## The tool

Every recipe runs the `ampio-mqtt` command line through `uvx`, so nothing
needs installing:

```sh
uvx --env-file <env-file> --from 'ampio-mqtt>=0.82.0' ampio-mqtt <command> ...
```

In the examples below, `ampio-mqtt` stands for that whole line.

- `probe` subscribes to a topic filter, publishes optional requests after
  subscribing, and prints every message with an `R` mark on retained
  replays.
- `logic analyze` decodes and checks the Designer logic. See
  [references/designer-logic.md](references/designer-logic.md).
- `logic leaves` lists what a rule can name, `logic plan` turns a change into
  a plan with a preview, `logic apply` writes the plan, and `logic restore`
  undoes it. See [references/writing-rules.md](references/writing-rules.md).

Every command, flag and exit code is in the library's
[command-line reference](https://github.com/pszypowicz/ampio-mqtt/blob/main/docs/command-line.md).

## Connection and credentials

- MQTT listens on TCP 1883 and websocket 9001, without TLS.
- The tool reads `AMPIO_HOST`, `AMPIO_PORT`, `AMPIO_USERNAME` and
  `AMPIO_PASSWORD`. Keep them in an env file and hand it to uvx with
  `--env-file`. uv parses the file itself, so the password never reaches a
  shell or `ps`. `--password-stdin` is the other way to pass it.
- **Single-quote any value that holds a `$`.** uv expands `$NAME` inside an
  unquoted or double-quoted env-file value, so half a password reaches the
  broker and the login fails with `[code:135] Not authorized`. Single quotes
  are the only form uv leaves alone.
- The topic namespace is the account's login name, as in
  `ampio/fromDB/<user>/...` and `ampio/control/<user>/...`.
- Start with a standard account. It sees only its own namespace and the
  objects granted to it. Switch to the admin account only when the standard
  one is silent. The `device_api` tree, the config tables, `logic snapshot`,
  `logic analyze`, `logic apply` and `logic restore` need admin. Those four
  `logic` commands always log in as `admin` and never read `AMPIO_USERNAME`,
  so hand them the admin password. `logic decode`, `logic check`,
  `logic leaves` and `logic plan` read only files.
- Never print, log, or write the password anywhere.

## Reading

Per-object `ob/<id>/state` topics are not retained, so a bare subscribe
waits for the next change. To read now, request the snapshot. One empty
publish to the account's `states` surface is answered in about 20 ms with
every object in the grant:

```sh
ampio-mqtt probe --topic 'ampio/fromDB/<user>/data/states' \
    --request 'ampio/control/<user>/states' --duration 4 --max-payload 0
```

The reply is `{"List": [{"id", "stan_json"}, ...]}`, and each `stan_json` is
`{state, desc, on}`. Covers carry `block` in place of `desc`. Regulator
(`reg`) objects carry `{state, cooling, mode, measureTemp, setTemperature,
on}`. An object missing from the whole reply is outside the account's grant.

`probe` prints each payload on one line, so it escapes backslashes and line
breaks (`\\`, `\n`, `\r`, `\t`, `\xNN`). The `stan_json` strings therefore
print with doubled backslashes. Undo the escapes before parsing a payload
from `--outfile` as JSON. Spell every flag in full, because `probe` refuses
abbreviations.

Admin reads:

| Read                                                                                  | Probe flags                                                                                                            |
| ------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------- |
| A config table (`devices`, `scenes`, `flag_conditions`, `data`, `groups`, and others) | `--topic 'ampio/fromDB/admin/config/#' --request ampio/control/admin/config --request-payload <table> --max-payload 0` |
| Every module's stored record in one reply                                             | `--topic device_api/from/list --request device_api/to/list --request-payload 0 --duration 25 --max 1 --max-payload 0`  |
| Every raw CAN channel, retained                                                       | `--topic 'ampio/from/#' --qos 0 --duration 10`                                                                         |

Use `--qos 0` for a retained sweep. The broker replays at most 1000
retained messages into a QoS 1 subscription and drops the rest. To find an
unknown surface, read its topic out of the Designer bundle as described in
[references/wire.md](references/wire.md) instead of guessing keywords.

## Commands

A command is the path `/api/set/<id>/<verb>/<arg>` published to
`ampio/control/<user>/api`, and the state echo follows in about 200 ms:

```sh
ampio-mqtt probe --topic 'ampio/fromDB/<user>/ob/<id>/state' \
    --request 'ampio/control/<user>/api' \
    --request-payload '/api/set/<id>/<verb>/<arg>' --duration 3
```

[references/wire.md](references/wire.md) lists the verbs and how many path
segments each one takes.

Rules for every command:

1. Prefer a virtual test object whenever one covers the case. It drives no
   CAN bus, so it has no physical effect. If none exists, ask the user to
   create one in Designer. Keep real devices for the final check.
2. Read the current value first and restore it afterwards.
3. Never guess an object id. Resolve names from the catalog
   (`data/devices`) or the states snapshot.
4. Send one command at a time, so each state echo maps to its command, and
   read the object's state just before each one. The probe is not the only
   writer, because the M-SERV's Matter bridge, the phone app and other
   clients write too.

Stop and re-check when you catch yourself thinking one of these:

- "The user named the device, so I can command it." A name is not
  permission.
- "I will restore it afterwards." Restoring does not make a target allowed.
- "Arm the alarm briefly to test." Never arm it without fresh approval and
  the user's PIN in this session.

## Designer logic

To explain or review what the installation does on its own, follow
[references/designer-logic.md](references/designer-logic.md). That covers
module conditions, integrations and scenes. The review sends no command and
writes to no module. Every fix comes out as steps the user takes in Designer,
or in the Ampio UNI app for a scene.

To add, change, delete or undo a module condition for the user, follow
[references/writing-rules.md](references/writing-rules.md) from its first
section on. Never give `--confirm` to `logic apply` or `logic restore` before
the user saw the preview with that id and said yes to it. The request for the
rule is not that yes, and neither is "just do it".

## Privacy

Keep host names, credentials, object ids, device names, and any `logic`
output out of commits, PRs, issues, and every other public artifact.
