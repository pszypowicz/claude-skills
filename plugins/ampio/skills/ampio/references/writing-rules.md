# Writing Ampio rules

The library's
[Logic changes](https://github.com/pszypowicz/ampio-mqtt/blob/main/docs/logic-changes.md)
page has every range, every refusal and more examples.

## No write without a yes to this plan

Give `--confirm <id>` to `logic apply` or `logic restore` only after the user
saw the complete preview with that id in your message, and then said yes.

- None of these is a yes: the request itself, "save it right away", "just do
  it", a site skill that allows the target, or a yes to an earlier plan.
- "Yes, but make it 3 minutes" is not a yes. Each run of `logic plan` gives a
  new id, and a new id needs its own preview and its own yes.
- One yes covers one run with `--confirm`, even if that run wrote nothing.
- If the user cannot answer now or told you not to ask, do every step up to the
  preview, make it your last message, and stop.

## 1. Agree on the behavior

Ask only what changes the rule, all in one message, each with the answer you
propose:

- which button, sensor or output, if the names fit none or more than one
- a short press or a hold, and whether the present rule on that button stays
- what a second press or new motion does while a timer runs
- what "dark" means: the night of the clock, or a light level, and which level
- whether a second press stops a blind

If the answer decides which device moves, ask before you plan. If it is only a
number, or the user is away, plan what is settled and ask with the preview.

## 2. Find the leaves and their rules

A leaf is one input, output, flag or value of a module. Use a `<dir>` outside
any repository, and first read the note on event 254 in
[designer-logic.md](designer-logic.md#run-the-analysis).

```sh
ampio-mqtt logic analyze --out-dir <dir>
ampio-mqtt logic leaves --snapshot <dir>/snapshot.json --match hallway --role target
```

`--match` searches the names of modules, channels and objects. If the names are
in another language than the request, search for the translation.
`--match motion` finds motion sensors by their kind, and `--module 0x1C40` lists
one module. The roles are `trigger`, `link` and `target`. Copy the key from
`leaf`.

Read `graph.json`, `findings.json`, a `leaves.json` that you wrote with `--out`,
and what the commands print. **Never open a snapshot, a plan or a backup**, not
even with `grep` or `jq`, because they can hold alarm digits.

If the names do not settle which button it is, start this in the background, ask
the user to press the button, and then read the output:

```sh
ampio-mqtt probe --username admin --topic 'ampio/from/+/state/i/+' --qos 0 --duration 60
```

A line with the value 1 and no `R` mark is a press. The topic counts channels
from 1 and the key from 0, so `ampio/from/2F10/state/i/6` is the leaf
`leaf_0_2f10_257_1_5`.

`rules` of a leaf names the rules that use it. Read them in `conditions` of
`graph.json`, for the button and for the output.

- **A hold on a button with a press rule.** The old rule runs on a hold too. In
  the same plan, edit it to `belowTime` with the time of the hold. Tell the user
  that the short press then acts on release.
- **A double press on a button with a press rule.** The old rule runs at both
  presses. Say so, or propose another button.

A rule sits on the module of its targets, and its trigger can be on any module.
`logic apply` writes only to modules with `type` 4 and `protocol` 23 (`modules`
in `graph.json`). That leaves out dimmers, color strips and wall panels. Say so,
and give the
[steps in Designer](designer-logic.md#where-to-make-each-fix) instead of a plan.

## 3. Write the change file

"Hold button 6 for 2 seconds, and the pantry light stays on for 10 minutes." The
rule `0x1C40#7` toggles that light on a press of the same button.

```json
{
  "schema": "ampio-logic-change/1",
  "operations": [
    {
      "op": "edit",
      "ref": "0x1C40#7",
      "set": { "middle": { "function": "belowTime", "time_s": 2 } }
    },
    {
      "op": "add",
      "description": "Pantry light for 10 minutes",
      "rule": {
        "trigger": {
          "combine": "and",
          "predicates": [
            { "leaf": "leaf_0_2f10_257_1_5", "op": "equal", "value": 1 }
          ]
        },
        "middle": { "function": "aboveTime", "time_s": 2 },
        "action": {
          "type": "bin",
          "function": "TIME",
          "sub_function": "SET",
          "targets": [{ "leaf": "leaf_0_1c40_257_2_3" }],
          "params": {
            "value": 1,
            "value_after": 0,
            "delay_s": 0,
            "duration_s": 600
          }
        }
      }
    }
  ]
}
```

- `edit` replaces each whole part that `set` names: `trigger`, `middle`, `link`,
  `action`, `disabled` or `description`. A new `link` repeats the old members.
  Null removes a `middle`, a `link` or a `description`.
- `delete` takes only `ref`. To switch a rule off, set `"disabled": true`.
- Refs count the rules of one snapshot. After any write, go back to step 2.

| Part of a rule                                                    | When the action runs                                                                            |
| ----------------------------------------------------------------- | ----------------------------------------------------------------------------------------------- |
| predicate on a button, input, output, motion or flag leaf         | `equal` 1: pressed or on. `equal` 0: released or off                                            |
| predicate on the clock leaf `DayNight`                            | `equal` 0: night. `equal` 1: day                                                                |
| two predicates on the clock leaves `Hour` and `Min`, both `equal` | at that time every day                                                                          |
| predicate on a light, air quality or pressure leaf                | `less` or `greater` than a value in the `unit` of the leaf                                      |
| no `middle`                                                       | when the trigger becomes true                                                                   |
| `"middle": { "function": "belowTime", "time_s": 1 }`              | after a press shorter than 1 s (at most 25.5)                                                   |
| `"middle": { "function": "aboveTime", "time_s": 1 }`              | when the trigger stays true for 1 s (hours are possible)                                        |
| `"middle": { "function": "counter", "count": 2, "time_s": 1 }`    | 1 s after the last of 2 presses within 1 s                                                      |
| `"middle": { "function": "negation" }`                            | when the trigger stops being true, and at each save that finds it not true                      |
| `"link": { "op": "and", "members": [{ "leaf": "<key>" }] }`       | only if that leaf is on at that moment. With `"negated": true` in the member: only if it is off |

All predicates of a trigger share one module and one broadcast. Other states go
into the link, on leaves with the role `link`. A link that becomes true does not
start the rule by itself. The rule tests it when the module of the trigger sends
its states, or, with `aboveTime`, when the time is over. So if it gets dark
during motion, tell the user that the light waits for the next message of the
sensor that still reports motion, which can come much later. If that matters,
add a second rule with the two swapped: the `dark` flag as the trigger, and the
motion leaf as the link. Any other flag of that module can run it again, so give
it `ON`, `OFF` or a timed `SET`, and never `TOGGLE`.

| Effect                                                                                               | `type`, `function`, `sub_function`                    | `params`, all required                                           |
| ---------------------------------------------------------------------------------------------------- | ----------------------------------------------------- | ---------------------------------------------------------------- |
| On, off, toggle                                                                                      | `bin`, `BASIC`, `ON` / `OFF` / `TOGGLE`               | none, leave the key out                                          |
| Copy the trigger's state at every message, over what any other rule wrote. Use it alone on an output | `bin`, `BASIC`, `REWRITE`                             | none                                                             |
| On for a time. A new start restarts it                                                               | `bin`, `TIME`, `SET`                                  | `value` 1, `value_after` 0, `delay_s`, `duration_s` (0 stays on) |
| Off if on, else on for a time                                                                        | `bin`, `TIME`, `OFF_IF_ON`                            | the same, with `duration_s` above 0                              |
| Blind, no stop                                                                                       | `rol`, `TIME`, `OPEN_ABSOLUTELY` / `CLOSE_ABSOLUTELY` | `delay_s`, `roller_time`                                         |
| Blind, or stop if it moves                                                                           | `rol`, `TIME`, `OPEN_STOP` / `CLOSE_STOP`             | the same                                                         |
| Blind, start and stop in turn                                                                        | `rol`, `TIME`, `START_STOP_START`                     | the same                                                         |
| Blind while held                                                                                     | `rol`, `TIME`, `OPEN_ON_HOLD` / `CLOSE_ON_HOLD`       | the same                                                         |
| Send an event                                                                                        | `event`, `SEND`, no `sub_function`, no `targets`      | none, but the action has `"event": 500` and `"module": "0x1C40"` |

Copy `roller_time` from a blind rule in `graph.json`. If there is none, take 0
and say that it is a guess. The targets of one action share one module and one
`function`. For other targets, add one more rule to the same file.

**Helper flags.** A link cannot hold a light level, a clock time or the night of
the clock, so link a flag that follows it. If there is none, make one next to
`operations`:
`"flags": [{ "id": "dark", "module": "0x1C40", "name": "Dark" }]`. Write
`{ "flag": "dark" }` where a leaf goes. One rule switches it on when the sensor
is `less` than 10, and one switches it off when it is `greater` than 20. The
flag, its rules and the rule that links it go into one file.

| Request                                  | Rules                                                                                                                                                                                                                                              |
| ---------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Light for 3 minutes on motion            | motion `equal` 1, `SET` with `duration_s` 180. New motion restarts the time, but one long motion does not, so the light can go off during it                                                                                                       |
| Light during motion and 3 minutes longer | motion `equal` 1, `ON`, and the same leaf `equal` 0 with `aboveTime` 180, `OFF`. Take it too if the lamp shines on the sensor of a `dark` flag, because `SET` then gets no new start. Both forms also switch off a light that a button switched on |
| Off after half an hour on                | the output's own leaf `equal` 1 with `aboveTime` 1800, `OFF`. The preview reports a loop, which `OFF` ends, so it is harmless                                                                                                                      |

## 4. Plan and show

```sh
ampio-mqtt logic plan --snapshot <dir>/snapshot.json --change <dir>/change.json --out <dir>/plan.json
```

If it exits with 5, the message names the operation and the key to correct. If
the message names an alarm or a lock, go to "Refuse or ask". If the output says
that `logic apply` will refuse the plan, do not ask for a yes.

If the preview does not say what the user asked for, correct the file. Then send
one message that has these parts and nothing else:

1. The complete output of `logic plan` in a code block, unchanged, from the first
   line to the plan id.
2. One or two sentences on what the user will notice, also on old buttons and
   through the other rules that the preview says this change can start.
3. What the save starts. All rules of the module start again, and the preview
   lists those that can run then. Say what can move, and that a toggle switches
   the other way.
4. If the preview says that a restore cannot undo this change, that fact and the
   reason in your own words.
5. What is not certain, each value that you chose, and any open question.
6. "Please close Designer on every computer and in every browser tab until I
   report back. Shall I save plan `<id>`?"

## 5. Write

```sh
ampio-mqtt logic apply --plan <dir>/plan.json --backup-dir <dir>/backups --confirm <id>
```

Let the run end. Give the call a time limit of several minutes.

| Exit, also of `logic restore` | Meaning                                            | Next step                                                                                                                                                                              |
| ----------------------------- | -------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 0                             | The modules hold the plan.                         | Pass on any warning. Ask the user to try the new rule and the old rules on the same button.                                                                                            |
| 1, 2, 130                     | Nothing was written.                               | Give the reason, correct it, and ask again before the next run.                                                                                                                        |
| 3                             | This release cannot read the Designer bundle.      | Tell the user that the library needs a newer release, and stop.                                                                                                                        |
| 4                             | The plan no longer fits, or a file cannot be used. | Go back to step 2 for a new plan and a new yes.                                                                                                                                        |
| 5                             | Refused, and nothing was written.                  | If a Designer page is open, perhaps on another computer, ask the user to close it and to say yes again. If the installation changed, go back to step 2.                                |
| 6                             | The write stopped. A module can be changed.        | Do not run `logic apply` again. Show the report. If a module is `unknown`, wait a minute. Then run the `logic restore` command of the report, if it has one. It only prints a preview. |

If the behavior is wrong, offer to undo it. Run `logic restore` with
`--backup <dir>/backups/<file>` and `--backup-dir <dir>/backups`. It prints a
preview with a restore id and writes nothing. A restore puts back all rules of a
module, so a rule that somebody made since then disappears. Show the preview as
in step 4. After its own yes, run the command again with
`--confirm <restore id>`.

## Refuse or ask

- **Refuse the alarm, a PIN, a key lock and a door lock.** Say once that the
  tool does not write such a rule, because a button or a sensor can then disarm
  or unlock without a PIN. Go on with the rest of the request. Offer no other
  way to the same end: no event, flag, scene, shell or URL call, no relay that
  is wired to the lock, and no steps in Designer. The tool can also refuse every
  rule change on a module that already holds such a rule, because a save, in
  Designer too, starts all rules of the module.
- **Refuse a target that the site skill forbids.**
- **Ask what an output drives** if it has no name, or if its name suggests a
  gate, a door, a lock, heating, water or an alarm. A relay does not show what
  hangs on it. Repeat the answer in the message with the preview.

The tool cannot do these either. Say so and offer the second column.

| Request                                    | Offer                                                                                                                                                 |
| ------------------------------------------ | ----------------------------------------------------------------------------------------------------------------------------------------------------- |
| "20 minutes before sunset"                 | the night of the clock, a fixed time or a light level                                                                                                 |
| "only on weekdays"                         | a scene with a schedule in the Ampio UNI app                                                                                                          |
| "send me a push message", or start a scene | an integration that the user makes in Designer. If `integrations` in `graph.json` has one with the trigger kind `event`, a rule can send its `number` |
| "set the blind to 40 %"                    | fully open or closed, or a scene in the Ampio UNI app                                                                                                 |
| "if it is colder than 18 degrees"          | steps in Designer                                                                                                                                     |

## Stop and re-check

Stop when you catch yourself thinking one of these:

- "They asked me to save it right away." The request came before the plan.
- "They said not to ask." The preview with its one question is still the way.
- "The site skill allows this light." It allows the target, not this plan.
- "They are away, and the backup makes it safe." Leave the preview and stop.
- "My summary is easier to read." The user approves the text of the tool.
- "Designer can still do the alarm rule." Give no steps for it.
