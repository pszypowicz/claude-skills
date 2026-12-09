# Reviewing Ampio Designer logic

Ampio Designer keeps the logic of an installation in four places, and a review
reads them together.

1. **Module conditions.** Each CAN module stores its own rules and runs them
   without the M-SERV. A condition has a trigger, an optional middle
   function, and an action. Most triggers listen to another module's
   broadcast, so the logic for one room often lives in a module elsewhere.
2. **Condition names and groups.** Designer keeps them on the M-SERV, keyed
   by a hash of the trigger and the action. Many conditions have no name.
3. **Integrations.** These are actions the M-SERV runs itself, such as
   calling a URL, running a shell command on the M-SERV, sending a push
   notification, running a scene, or driving Sonos, an IP radio or a Tedee
   lock. A condition reaches integration N by firing event `60000 + N`, and
   deleting that condition detaches the integration and leaves the row in
   place. An integration can also start when a flag rises or falls
   (`trigger.kind` `flag_rising` or `flag_falling`). One with no trigger at
   all is `detached`. Designer hides it, but its fields stay on the M-SERV.
4. **Scenes.** A scene is a list of object actions with delays and optional
   schedules, and the M-SERV runs it.

The library's
[Designer logic reference](https://github.com/pszypowicz/ampio-mqtt/blob/main/docs/designer-logic.md)
defines every field below.

## Run the analysis

`logic analyze` needs the admin password and always logs in as `admin`. Give
it an output directory outside any repository, because `snapshot.json` holds
the integration secrets verbatim.

```sh
ampio-mqtt logic analyze --out-dir <dir>
```

| Exit | Meaning                                                                                    | What to do                                                                        |
| ---- | ------------------------------------------------------------------------------------------ | --------------------------------------------------------------------------------- |
| 0    | Done. Findings never change the exit code.                                                 | Read the files.                                                                   |
| 1    | The broker or the M-SERV refused, dropped or did not answer, or the bundle download failed | Check the host, and that the password is the admin's.                             |
| 2    | A flag or setting is wrong, or the output directory cannot be written                      | Fix the command line against the command-line reference.                          |
| 3    | This release cannot read the Designer bundle                                               | Tell the user the library needs a newer release, and stop. Do not decode by hand. |
| 4    | A cache entry or input file cannot be used                                                 | Run `logic catalogue --refresh`, then `analyze` again.                            |
| 130  | Interrupted                                                                                | Run it again. The directory keeps its old files.                                  |

After a run that exits with 0, follow these rules.

- Read `graph.json` and `findings.json` only. **Never open `snapshot.json`**,
  because it holds integration URLs, shell commands and tokens verbatim.
- Check the `schema` field of both files first. Go on only with
  `ampio-logic-graph/1` and `ampio-logic-findings/1`. A schema that ends in
  another number, such as `/2`, means this guide and the library have drifted
  apart, so stop and say so.
- Values that can hold a secret or show when the logic was edited arrive
  masked as `***`, `*** (N chars)` or `*** (N items)`. Names and
  descriptions are not masked. Run with `--reveal` only when the user asks
  to see a masked value, and do not keep that output.

## Reading the graph

- Refs are strings. A module is its mac (`0xC0DE`). A condition is the
  holder's mac plus its 0-based ordinal (`0xC0DE#3`). An object is its
  decimal id.
- `leaves` joins CAN channels to objects, and one leaf can map to several
  objects. Name a subject by its object name when it has one, and by module
  and channel when it does not.
- `events` lists who fires and who hears each event number, and which
  integration it reaches.
- `unsupported` lists what was not decoded. Modules on protocol 25 or later
  land here. Say plainly in the review that they were not analyzed.
- An action marked `unverified` uses a layout the library does not hold as
  proven. Present its effect as likely, and say that no live record confirms
  the layout.
- The graph can differ from what Designer shows for the same record. Before
  telling the user Designer is wrong, read "Where the graph differs from
  Designer's view" in the library reference.

Middle functions (`middle.function`) decide when a matching trigger fires the
action, and `middle` is null when a condition has none. Designer describes
each function only by a label and the values it asks for, so the table gives
that label and the field that holds each value. `raw` always holds the stored
values.

| Function             | Designer's label              | Values                                                                                                                                                     |
| -------------------- | ----------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `simple`             | Simple                        | None.                                                                                                                                                      |
| `aboveTime`          | Duration measurement          | Designer asks for a "Minimum time" in seconds, and the graph gives it as `time_s`.                                                                         |
| `counter`            | Count occurences              | Designer asks for an "Expected pulses count" from 1 to 255 and a "Summary time" up to 25.5 s. The graph gives them as `count` and `time_s`.                |
| `differentPrevState` | Condition changed             | None.                                                                                                                                                      |
| `negation`           | Negation                      | None.                                                                                                                                                      |
| `belowTime`          | Maximum impulse time          | Designer asks for a "Maximum time" up to 25.5 s, and the graph gives it as `time_s`.                                                                       |
| `event`              | No label                      | None.                                                                                                                                                      |
| `eventCnt`           | No label                      | Designer does not interpret this function. The graph marks it `middle.unverified: true` and gives only `raw`.                                              |
| `aboveTimeLong`      | Duration measurement          | Designer shows it as the same function as `aboveTime`, and stores it this way when the minimum time is above 25.5 s. The graph gives the time as `time_s`. |
| `differentPrev`      | Compare with the previous one | None.                                                                                                                                                      |
| `unknown_<n>`        | No label                      | Numbers 10 to 15 have no name. The graph gives only `raw`.                                                                                                 |

`time_s` is set only for `aboveTime`, `counter`, `belowTime` and
`aboveTimeLong`, and `count` only for `counter`. Read every function from its
label and values alone, and do not claim more about its timing than they say.

## Findings the library reports

`findings.json` holds the mechanical checks, sorted by severity. A finding
with `designer: true` repeats a check Designer itself runs on save, so the
user may have seen it there already. The Designer column marks those codes.

| Severity | Code                    | Designer | Meaning                                                                                                                                                                                                     |
| -------- | ----------------------- | -------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| error    | `dangling-link`         | no       | The condition's link points past the end of its module's link table.                                                                                                                                        |
| error    | `infinite-repeat`       | yes      | An enabled condition repeats its action at an interval (`params.interval_s`) above 0, and its trigger is an event or its middle function is one of the four that Designer's check names.                    |
| error    | `mac-collision`         | no       | More than one device entry has the same user mac, so a trigger, a link entry or a description key that names this mac is ambiguous.                                                                         |
| error    | `missing-integration`   | no       | An enabled condition fires an event number of 60000 or more, and no integration with an event trigger has that number.                                                                                      |
| error    | `same-event`            | yes      | An enabled condition has an event trigger whose `first_value` equals the event its own action fires. One finding lists every such condition.                                                                |
| warning  | `duplicate`             | yes      | The condition has the description key of an earlier condition on its module. Disabled conditions count too.                                                                                                 |
| warning  | `orphan-integration`    | no       | An integration with an event trigger has a number of 60000 or more, and no enabled condition fires it.                                                                                                      |
| warning  | `rewrite-conflict`      | yes      | Enabled conditions with a broadcast trigger write one target more than once, and at least one write is a rewrite. Only actions that pass the rewrite gate count, and all group targets count as one target. |
| warning  | `scene-unknown-object`  | no       | A scene action names an object that `objects` does not have. The graph lists only the objects the library admits.                                                                                           |
| warning  | `unknown-source`        | no       | A broadcast trigger or a link member names a source that no device entry has as its user mac. A trigger with `group` 5 does not count.                                                                      |
| warning  | `unknown-target`        | no       | The action targets a leaf whose `in_tree` is false.                                                                                                                                                         |
| info     | `detached-integration`  | no       | The integration has no trigger. Designer hides it and can use its id again, but its fields and their secrets stay on the M-SERV.                                                                            |
| info     | `disabled`              | no       | The condition is disabled.                                                                                                                                                                                  |
| info     | `object-without-module` | no       | The object's leaf is in the CAN group, and its entry in `leaves` has no module.                                                                                                                             |
| info     | `orphan-description`    | no       | `orphan_descriptions` is not empty. One finding gives the count of its rows.                                                                                                                                |
| info     | `unfired-event`         | no       | A condition hears an event number that no condition fires. The app or `/api` can still fire it.                                                                                                             |
| info     | `unheard-event`         | no       | An enabled condition fires an event number below 60000 that no condition hears and no integration with an event trigger has.                                                                                |
| info     | `unresolved`            | no       | A predicate, a link member, the event trigger or the action is unresolved. A raw predicate with `in_tree` false also counts.                                                                                |
| info     | `unsupported-module`    | no       | The graph has an unsupported entry. Each entry gives one finding, with its module as the subject when it has one.                                                                                           |

## Judgment pass

The library leaves these to you. Work through each one against `graph.json`.

- **Opposing writes.** Two conditions drive one output in opposite
  directions, such as a toggle next to an explicit on or off, or an on and
  an off on overlapping triggers. The library flags only REWRITE conflicts.
- **Timing chains.** Some timed conditions fire events that other conditions
  hear. These use the duration, maximum impulse time or counting functions.
  Check that their times fit together.
- **Fan-out.** One module's broadcast drives many others. Name it as a
  single point of failure.
- **Shell integrations.** A `bash_function` runs a command on the M-SERV.
  The graph masks the command, so ask the user what each one is for, and ask
  directly whether any of them reboots the M-SERV or stops a service.
- **URL integrations.** The graph keeps the scheme, host and port. Name the
  receiving host and nothing more.
- **Scenes.** Look for scenes that point at objects that no longer exist,
  and for inactive scenes.
- **Names.** Look for unnamed conditions in a group that matters, and
  propose names for them.
- **Disabled conditions.** Ask whether each is leftover or deliberate.

## Writing the review

1. **Architecture.** Describe which modules drive which, grouped by
   condition group or room. Then describe the integrations and scenes and
   what fires them.
2. **Findings.** List them with the most severe first. For each one, say
   what is wrong, name the subjects (object or module name, with the ref in
   brackets), and say why it matters.
3. **Fixes.** For each finding you propose to fix, give the steps in
   Designer, the risk of applying them, and how to confirm the result. The
   confirmation is a fresh `logic analyze` compared with this one, plus a
   live test only when a site skill allows that target.

The review never writes to a module. The user makes each change in Designer
and sends it to the modules from there.

## Designer navigation

Designer's top bar holds **Devices**, **Locations**, **Logic**,
**Application** and **Settings**. These paths lead to each part of the logic.

- **A module's conditions.** In **Devices**, open the module and then its
  **Logic** tab. **Conditions** lists the conditions with a broadcast
  trigger, and **Events** lists the ones an event starts.
- **Every condition in one list.** **Logic** has the same **Conditions** and
  **Events** tabs for the whole installation.
- **A condition's details.** The normal layout of a conditions list shows
  each condition in full. In the compact layout (**Show compact layout**),
  the button at the end of a row opens that condition's details. A
  condition with linked conditions also shows a **Linked** icon that opens
  the same details.
- **Condition groups.** A conditions list shows conditions under their
  group, and each group header shows the name and the id. A group without a
  name reads **Conditions group** and its id, and conditions outside any
  group sit under **Ungrouped**. The header has **Change name**, and **Add
  to group** and **Remove from group** move the selected conditions.
- **Integrations.** **Settings** > **Integrations** lists each integration
  with its **Trigger** (**Event**, **Rising edge** or **Falling edge**), its
  **Number** and its **Action**. A condition that fires an integration also
  shows the integration's action in its own action cell.
- **Event names.** **Settings** > **Resources** lists the event numbers and
  their descriptions.
- **Scenes.** Designer has no scene list. In **Application**, the editor of
  an object shows the scenes that use it under **Used in scenes**. A scene
  integration finds its scene by **Scene name**, **Scene name contains** or
  **Scene ID**.

Confirmed against a live Designer.

## Privacy

`graph.json` and `findings.json` carry device names and macs even when
masked. Keep them on the local machine, and never paste them into an issue,
a PR or a commit.
