# Reviewing Ampio Designer logic

Ampio Designer programs an installation in four places, and a review reads
them together.

1. **Module conditions.** Each CAN module stores its own rules and runs them
   without the M-SERV. A condition has a trigger, an optional middle
   function, and an action. Most triggers listen to another module's
   broadcast, so the logic for one room often lives in a module elsewhere.
2. **Condition groups and descriptions.** A condition's group is its `id`,
   which the module stores in the condition's own record. An id of 1024 or
   more names a nested group, and its low 10 bits (`id & 1023`) name the
   group around it. Only the descriptions and the group names live on the
   M-SERV, in Designer's data table. Designer keys each description by the
   bytes of the trigger, the action and the condition's link entries. Many
   conditions have no description.
3. **Integrations.** These are actions the M-SERV runs itself, such as
   calling a URL, running a shell command on the M-SERV, sending a push
   notification, running a scene, or driving Sonos, an IP radio or a Tedee
   lock. A condition reaches integration N by firing event `60000 + N`, and
   deleting that condition detaches the integration and leaves the row in
   place. An integration can also start when a flag rises or falls
   (`trigger.kind` `flag_rising` or `flag_falling`). One with no trigger at
   all is `detached`. Designer hides it, but its fields stay on the M-SERV.
4. **Scenes.** A scene is a list of object actions with delays and optional
   schedules, and the M-SERV runs it. Scenes are made and edited in the
   Ampio UNI mobile app, and Designer has no scene editor.

The app also has its own automations (**Account** > **Automation**). They
live in a separate table that this analysis does not read, so say in the
review that they were not covered.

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

`logic analyze` and `logic snapshot` ask the M-SERV for a discovery refresh,
and the M-SERV answers by raising bus event 254. A passive listener such as
`probe` without `--request` does not cause it. The graph has an
`events["254"]` entry only when a condition fires or hears that event.

- Before the first run on an installation, tell the user that the run makes
  the M-SERV raise event 254.
- Before a rerun, check `events["254"].heard_by` in the previous graph. If it
  names a condition, tell the user before the run that the run fires that
  condition.
- After the run, check `events["254"].heard_by` in the new graph. If a
  condition hears the event, tell the user that every run fires that
  condition.

### Exit codes of `logic analyze`

| Exit | Meaning                                                                                                                       | What to do                                                                                                                                                                                                |
| ---- | ----------------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 0    | Done. Findings never change the exit code.                                                                                    | Read the files.                                                                                                                                                                                           |
| 1    | The broker or the M-SERV refused, dropped or did not answer, the bundle download failed, or another error stopped the command | Check the host, and that the password is the admin's.                                                                                                                                                     |
| 2    | A flag or setting is wrong or missing, or the output directory cannot be written                                              | Add a missing setting, such as the host or the password, to the env file. Fix a wrong flag against the [command-line reference](https://github.com/pszypowicz/ampio-mqtt/blob/main/docs/command-line.md). |
| 3    | This release cannot read the Designer bundle                                                                                  | Tell the user the library needs a newer release, and stop. Do not decode by hand.                                                                                                                         |
| 4    | A cache entry cannot be used                                                                                                  | Run `logic catalogue --refresh --out <dir>/catalogue.json`, then `analyze` again.                                                                                                                         |
| 130  | Interrupted                                                                                                                   | Run it again. The directory keeps its old files.                                                                                                                                                          |

After a run that exits with 0, follow these rules.

- Read `graph.json` and `findings.json` only. **Never open `snapshot.json`**,
  because it holds integration URLs, shell commands and tokens verbatim.
- Check the `schema` field of both files first. Go on only with
  `ampio-logic-graph/1` and `ampio-logic-findings/1`. A schema that ends in
  another number, such as `/2`, means this guide and the library have drifted
  apart, so stop and say so.
- Values that can hold a secret or show when the logic was edited arrive
  masked as `***`, `*** (N chars)` or `*** (N items)`. A condition's
  `record` reads null unless the graph is revealed, so a null `record` does
  not mean the condition has no record. Names and descriptions are not
  masked. Run with `--reveal` only when the user asks to see a masked value,
  and do not keep that output.

### Decoding a snapshot again

To decode a snapshot again without the broker, for example after a library
update, write the new files to a new directory outside any repository.
`logic decode --out` does not create that directory, so make it first with
`mkdir -p`. The two `logic` commands read only files, and the tool reads the
snapshot for you.

```sh
mkdir -p <new-dir>
ampio-mqtt logic decode --snapshot <dir>/snapshot.json --out <new-dir>/graph.json
ampio-mqtt logic check --graph <new-dir>/graph.json --out <new-dir>/findings.json
```

For `logic decode`, exit 2 means the output path cannot be written, and exit 4
means the snapshot or the catalog cannot be used, in which case run
`logic analyze` again when the broker is reachable.

## Reading the graph

- Refs are strings. A module is its factory mac (`modules[].mac`, such as
  `0xC0DE`). A condition is the holder's mac plus its 0-based ordinal
  (`0xC0DE#3`). An object is its decimal id.
- Triggers, link entries and leaf keys name a module by its user mac, which
  can differ from its factory mac. To map which module drives which, join
  `conditions[].trigger.source` and `conditions[].link.members[].source` to
  `modules[].user_mac`, and take a leaf's module from `leaves.*.module`.
  `known_source` is false when no module has that user mac.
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
action, and `middle` is null when a condition has none. The table gives
Designer's label for each function, when the action runs, and the field that
holds each value Designer asks for. The "When the action runs" column follows
the library's
[middle-function table](https://github.com/pszypowicz/ampio-mqtt/blob/main/docs/designer-logic.md#middle-function),
which takes it from Ampio's knowledge base. The module evaluates the middle
function, so the library does not check these rules. `raw` always holds the
stored values.

| Function             | Designer's label              | When the action runs                                                                                               | Values                                                                                                                                      |
| -------------------- | ----------------------------- | ------------------------------------------------------------------------------------------------------------------ | ------------------------------------------------------------------------------------------------------------------------------------------- |
| `simple`             | Simple                        | When the condition becomes true.                                                                                   | None.                                                                                                                                       |
| `aboveTime`          | Duration measurement          | Only after the condition stays true for `time_s`.                                                                  | Designer asks for a "Minimum time" in seconds, and the graph gives it as `time_s`.                                                          |
| `counter`            | Count occurences              | For a multiple press. Designer counts the occurrences of the condition, up to 255.                                 | Designer asks for an "Expected pulses count" from 1 to 255 and a "Summary time" up to 25.5 s. The graph gives them as `count` and `time_s`. |
| `differentPrevState` | Condition changed             | Ampio's knowledge base gives no rule.                                                                              | None.                                                                                                                                       |
| `negation`           | Negation                      | When the condition becomes false.                                                                                  | None.                                                                                                                                       |
| `belowTime`          | Maximum impulse time          | For a short press, when the condition stays true for less than `time_s`.                                           | Designer asks for a "Maximum time" up to 25.5 s, and the graph gives it as `time_s`.                                                        |
| `event`              | No label                      | Ampio's knowledge base gives no rule.                                                                              | None.                                                                                                                                       |
| `eventCnt`           | No label                      | Ampio's knowledge base gives no rule. Designer does not offer this function, and it shows the condition as Simple. | The graph marks it `middle.unverified: true` and gives only `raw`.                                                                          |
| `aboveTimeLong`      | Duration measurement          | As for `aboveTime`.                                                                                                | Designer stores this form when the minimum time is above 25.5 s. The graph gives the time as `time_s`.                                      |
| `differentPrev`      | Compare with the previous one | Ampio's knowledge base gives no rule.                                                                              | None.                                                                                                                                       |
| `unknown_<n>`        | No label                      | Ampio's knowledge base gives no rule. Designer shows the condition as Simple.                                      | Numbers 10 to 15 have no name. The graph gives only `raw`.                                                                                  |

`time_s` is set only for `aboveTime`, `counter`, `belowTime` and
`aboveTimeLong`, and `count` only for `counter`. Where the table gives no
rule, describe the function by its label alone, and do not claim more about
its timing than the table says.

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
- **Descriptions.** Look for conditions without a description in a group
  that matters, and propose descriptions for them.
- **Disabled conditions.** Ask whether each is leftover or deliberate.

## Writing the review

1. **Architecture.** Describe which modules drive which, grouped by
   condition group or room. Then describe the integrations and scenes and
   what fires them.
2. **Findings.** List them with the most severe first. For each one, say
   what is wrong, name the subjects (object or module name, with the ref in
   brackets), and say why it matters.
3. **Fixes.** For each finding you propose to fix, give the steps in
   Designer, or in the Ampio UNI app for a scene, the risk of applying them,
   and how to confirm the result. The confirmation is a fresh `logic analyze`
   into a new `--out-dir`, so the old files stay for the comparison. Add a
   live test only when a site skill allows that target, or the user approves
   it.

Keep these limits in mind when you write the fixes.

- **Groups and descriptions.** Moving a condition to another group changes
  its `id` in the module's record, so the module gets a rewritten record as
  it does for any other condition edit. Renaming a group or editing a
  description changes only Designer's data table on the M-SERV, and no
  module changes.
- **Scenes.** Give scene fixes as steps in the Ampio UNI app, because
  Designer cannot edit a scene. "Where to make each fix" below has the app
  path. The app can limit what a user other than the scene's owner may
  change.
- **Integrations.** Designer does not show every integration in one place.
  "Where to make each fix" below says where each integration finding leads.

The review never writes to a module. The user makes each change in Designer,
or in the Ampio UNI app for a scene. Only a condition change goes to the
modules, and the user sends it from Designer. If the user asks you to write a
condition change for them, the review is over. Follow
[writing-rules.md](writing-rules.md), which needs a yes to the preview of each
plan.

## Where to make each fix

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
- **Integrations.** **Settings** > **Integrations** lists only the
  integrations that have a trigger and a number below 60000. These are the
  ones a flag starts and the ones a low event number starts. The table shows
  each one's **Trigger** (**Event**, **Rising edge** or **Falling edge**),
  **Number** and **Action**. An integration that a condition fires through
  `60000 + N` is missing from that table. Edit it in the action cell of the
  condition that fires it, where Designer shows the integration's action.
  - For `missing-integration`, open the condition that fires the number. Its
    action cell offers **Choose action**. Picking an action there creates a
    new integration and points the condition at its number, so the
    condition changes too and has to be sent to its module.
  - For `orphan-integration`, Designer shows the integration only in the
    action cell of a disabled condition that still fires its number.
    `integrations[].fired_by` lists disabled conditions too, so it shows
    whether one exists. Ask whether the integration should run. If it
    should, enable that condition. If it should not, delete the condition,
    which detaches the integration and leaves its fields on the M-SERV.
    With no such condition, Designer does not show the integration
    anywhere, so give no Designer steps.
  - For `detached-integration`, Designer does not show the integration
    anywhere. Give no Designer steps, and tell the user that its fields and
    their secrets stay on the M-SERV.
- **Event names.** **Settings** > **Resources** lists the event numbers and
  their descriptions.
- **Scenes.** Designer has no scene list. In **Application**, the editor of
  an object shows the scenes that use it under **Used in scenes**. A scene
  integration finds its scene by **Scene name**, **Scene name contains** or
  **Scene ID**.
- **Editing a scene.** In the Ampio UNI app, **Account** > **Scenes** lists
  the scenes. A scene's menu has **Remove from scenes**, **Edit name and
  place**, **Edit ID**, **Copy scene**, and **Enable** or **Disable**. The
  dialog that edits a scene's name and place is titled **Edit scene**.
  **Edit ID** matters to a scene integration that selects its scene by
  **Scene ID**, so check those integrations before changing an ID. Inside a
  scene, **Devices** holds the object actions, each with its own delay, and
  **Schedule** holds the times it runs.
- **`scene-unknown-object`.** The finding also fires for an object that
  exists but that the library does not admit, such as a hidden object, an
  object with an empty or unreadable leaf, or a row the M-SERV creates
  itself. First confirm in Designer that the object id really no longer
  exists. Only then remove the object from the scene's **Devices**, or add
  the object that replaced it.

These paths come from the interface text of Designer and of the app.

## Privacy

`graph.json` and `findings.json` carry device names and macs even when
masked. Keep them on the local machine, and never paste them into an issue,
a PR or a commit.
