# Ampio wire reference

Details behind the recipes in SKILL.md.

## Finding a surface

To find the topic of an unknown surface, read it out of the Designer web bundle
the M-SERV serves at its own root. That bundle carries the literal topic
string for every surface the vendor's own app uses, so it enumerates what
keyword guessing can only sample. It also embeds the `/api` OpenAPI spec.
Fetch it in two steps into a new empty directory, because it is a download
from a device, and search it with Python:

```sh
curl -s http://<host>/ | grep -o 'assets/[a-zA-Z0-9._-]*\.js'
curl -s -o <empty-dir>/bundle.js http://<host>/assets/<name>.js
```

The file is about 15 MB of minified JavaScript. `grep -o` with a wide
context window fails on it ("exceeds complexity limits"), so slice it with
`python3 -I` and `str.index` instead.

## Command routes

A command is the path `/api/set/<id>/<verb>/<arg>` published to
`ampio/control/<user>/api`, and the state echo follows in roughly 200 ms.

The spec declares three command routes, and it routes on **segment count**
before it looks at the verb:

| Segments | Template                                  | Declared verbs                                                                                                                                            |
| -------- | ----------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 2        | `/api/set/{id}/{function}`                | `turnOn`, `turnOff`, `open`, `close`, `stop`, `switch`                                                                                                    |
| 3        | `/api/set/{id}/{function}/{value}`        | `setValue`, `setColor`, `setColorW`, `setRollerPos`, `setVolume`, `setInput`, `setSeek`, `setText`, `setHeatingMode`, `setVirtualTemp`, `setVirtualValue` |
| 4        | `/api/set/{id}/{function}/{value}/{time}` | `setValue` alone                                                                                                                                          |

Several verbs that work are absent from the spec (`setColors`, `setWW`,
`setWWPower`, `setTemperature`, `arm`, `disarm`, `setFakeValue`), so the
spec lists fewer verbs than the M-SERV accepts.

## Time arguments

Send a time argument only for a verb the four-segment row names. The rest of
this section was observed on one CCT (`ledww`) light on one installation. A
four-segment `setWWPower/<power>/<n>` was accepted and echoed, it applied the
power, and it overwrote the color-temperature byte with a value that followed
neither `<n>` nor the prior reading (143 or 144 across four trials). A
four-segment `setValue/<v>/<n>` was also accepted on that light, although the
three-segment `setValue/<v>` was dropped, and it wrote the power while zeroing
the color temperature. No time argument produced a revert on that light. The
route table explains why a four-segment call behaves unlike its verb. The byte
values are observations that no decoded rule explains.

## Quirks

- The M-SERV publishes at QoS 1, the Designer app at QoS 0. Subscribe at
  QoS 2 to see the publisher's original QoS, because the broker delivers at the
  lower of the two QoS levels and never raises it.
- The broker replays retained values into a QoS 1 subscription through a
  queue of 1000 messages per client and drops the surplus. A large
  installation's admin raw tree can exceed that. Use
  `ampio-mqtt probe --qos 0` for a complete retained sweep, and read the `R`
  column to tell a replay from a live push. The `ampio/from/+/b/4F`
  diagnostics frames are retained, and
  `ampio/fromDB/<user>/ob/+/state` is not on either tier.
- `data/params_devices` is served unfiltered to non-admin accounts (the
  full id catalog).
- `rgbw` objects ignore `turnOn`, `turnOff`, and `switch`. `setColors` is
  the only switching verb. Restore the value read before the test, and note
  that `setColors 0/0/0/0` turns the light off.
- The authoritative `/api` verb list is the OpenAPI spec embedded in the
  web bundle at `http://<host>/assets/index-*.js`.
- A Designer save publishes `config/save/objects`, `matterReload`, then
  `refresh` on the `data` surface about five seconds later. In that second
  the M-SERV pushes `data/devices`, `md5/devices`, and `data/params_devices`
  into every account namespace, admin included, with no request from that
  account. `config/devicesDetails` is never pushed. The retained
  `ampio/fromDB/<user>/md5/<table>` topics exist on both tiers. Watch with a
  passive `ampio-mqtt probe` on the namespace, which needs zero publishes.
- A virtual test object drives no CAN bus. The M-SERV holds its state
  itself, so such an object publishes on the per-object topic alone and
  never on the raw tree. It answers a question about the M-SERV's own
  command handling. It cannot answer one about a module's frames or a
  module's own behavior, which needs real hardware.
- **The probe is not the only writer.** The M-SERV runs its own Matter
  bridge, which is an ordinary MQTT client of the same `/api` surface, so an
  object can change with no command from the probe. In one observed case a
  plain `setWWPower` held the CCT coldness axis in four runs and zeroed it in
  a fifth, from a byte-identical settled start, with no command in between.
  Re-measure a one-off deviation before it reaches a document. Where the
  value decides a claim, read the settled snapshot rather than the command
  echo, and repeat the run from a verified start.
- Every HTTP path returns the single-page-app fallback with a 200, so no
  server file is readable over HTTP.
- `logs/v1/ampio-server/info` carries a constant `mod` of `ampio-server` and
  logs process launches rather than command dispatch, so it does not trace a
  command to its frame.
- Port 8060 serves the same REST API as the `/api` MQTT surface.
- Protocol reference in the ampio-mqtt repo:
  [protocol.md](https://github.com/pszypowicz/ampio-mqtt/blob/main/docs/protocol.md),
  [account-tiers.md](https://github.com/pszypowicz/ampio-mqtt/blob/main/docs/account-tiers.md),
  and
  [untapped-surfaces.md](https://github.com/pszypowicz/ampio-mqtt/blob/main/docs/untapped-surfaces.md).

## Vendor sources

Ampio publishes its own Node-RED integration, which is the best public
reference for the CAN write tree. It needs no credentials and touches no
hardware.

- npm `node-red-contrib-ampio`, published by Ampio Sp. z o.o. Repo
  `ampio-com/node-red-contrib-ampio`, the org's only code repo.
- `ampioin/db/devtypes.json` lists 84 module types, each with `inoptions`
  and `outoptions`. This is the upstream of the library's own
  `src/ampio_mqtt/_devtypes.json`.
- `ampioin/db/invaltypes.json` and `outvaltypes.json` name the read and
  write value-type vocabulary.
- `ampioin/out.js` holds the write leaves and two literal frame encodings:
  `ir` sends raw `8206<channel>`, and `afu8` sends raw
  `7AF9<value><channel>`. Neither frame carries a time field.

The vendor's node is a client of `ampio/to/<mac>`. It writes the CAN tree
directly and bypasses `/api`, so it does not show how the M-SERV maps an
`/api` verb.
