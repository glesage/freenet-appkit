# freenet-appkit

Freenet on iOS and Android: demo apps, a measurement harness, the support matrix and device results for plan 1.1 Mobile feasibility and supported profiles.

The Rust side lives in the [mobile fork of freenet-core](https://github.com/glesage/freenet-core) as `crates/mobile` (package `freenet-mobile`). It embeds a node in the app process and exposes it to Swift and Kotlin through [UniFFI](https://mozilla.github.io/uniffi-rs/latest/). This repository packages that library for each platform and builds the apps on it.

```mermaid
flowchart LR
  subgraph phone["iOS or Android app"]
    web["River or Atlas web UI<br/>(WKWebView / WebView)"]
    page["Bundle test page<br/>(verified files)"]
    native["Swift or Kotlin screens"]
    host["Host: lifecycle, bridge, alerts"]
    node["freenet-mobile<br/>(embedded Core node)"]
  end
  web -- "HTTP and WebSocket on 127.0.0.1" --> node
  page -- "JSON bridge" --> host
  page -- "WebSocket on 127.0.0.1" --> node
  native -- "UniFFI calls" --> node
  host -- "start, stop, events" --> node
  node -- "UDP" --> peers["Gateways and peers"]
```

## What is here

| Path | Contents |
| --- | --- |
| `Package.swift`, `Sources/FreenetAppKit/` | Swift package: the generated bindings, directory helpers, the Keychain key store and the WebView bridge host |
| `android/appkit/` | Kotlin library: the generated bindings, the native libraries for each ABI, the Keystore key store and the bridge host |
| `ios/` | iOS demo app (SwiftUI) |
| `android/demo/` | Android demo app |
| `web/bridge-test/` | The host-served test page for the JSON bridge and the SHA-256 manifest |
| `harness/` | Host-side harness: builds, launches scenarios on simulators, emulators and devices, collects results and renders reports |
| `fixtures/` | Shared protocol fixtures written on desktop, and the pins for River's and Atlas's website containers |
| `results/` | Stored results, one folder per run |
| `docs/` | [Support matrix](docs/support-matrix.md), [device results](docs/device-results.md), [distribution review](docs/distribution-review.md) and [findings](docs/findings.md) |

## The demo apps

Both apps have the same five screens.

| Screen | What it shows |
| --- | --- |
| River | River's web UI, served by the embedded node from River's website container |
| Atlas | Atlas's web UI, served the same way |
| Bridge | A test page from the app's own files: the JSON bridge, the manifest check and the page's own WebSocket to the node |
| Native | Swift or Kotlin calling put, get, update and subscribe directly, compared with the desktop fixture values |
| Node | Status, network profile, alert permission, conformance and fixture runs, build details |

The node runs only while the app is in the foreground. It stops when the app moves to the background and starts a fresh session when the app returns. Message alerts appear only while the app is open.

Three network profiles. The apps start on Public until you pick another one on the Node screen:

| Profile | The node | River and Atlas come from |
| --- | --- | --- |
| Local | An isolated node, nothing leaves the phone | The pinned containers in the app, stored into the node on first use |
| Test gateway | Joins through a gateway override | The isolated gateway on the development Mac |
| Public | Joins through the public gateway index | The live network |

## Build and run

The default build uses Core **1.0.0** from the mobile fork at `8b064c24`, which carries the UniFFI crate. River's published web UI is **30000456** and Atlas's is **12**. The room contract comes from River at `f5235006` and the index contract from Atlas at `0b53464c`. The Git revisions are in `scripts/fetch-sources.sh` and the signed website container hashes are in `fixtures/webapps.json`.

### iOS simulator

On an Apple silicon Mac with Xcode, an installed iOS Simulator runtime, Rustup and Python 3, run these commands from the repository root. The first fetch downloads the Git sources. The second reads River and Atlas from public Freenet peers for the offline profile.

```bash
scripts/fetch-sources.sh
(cd build/deps/freenet-core && rustup target add aarch64-apple-ios-sim)
scripts/fetch-webapps.sh
scripts/prepare-resources.sh
TARGETS=sim scripts/build-ios.sh
harness/build-ios-app.sh Debug simulator
open ios/AppKitDemo.xcodeproj
```

Select the **AppKitDemo** scheme and an iPhone simulator in Xcode, then press **Run**. The app opens River on the public network. For the bundled version, select **Local (offline)** on the Node screen.

The source checkouts and XCFramework live under `build/`. To include a physical iPhone slice, add `aarch64-apple-ios` to the Core toolchain and run `scripts/build-ios.sh` with its default targets. To regenerate the checked-in protocol values after changing Core, run `scripts/generate-fixtures.sh` before preparing resources.

### Android

Use the same source and resource preparation steps with the Android SDK and NDK r29. Run the Android build from the repository root.

```bash
(cd build/deps/freenet-core && rustup target add aarch64-linux-android x86_64-linux-android armv7-linux-androideabi)
scripts/build-android.sh && harness/build-android-app.sh Release
```

Then run scenarios. The app runs each scenario itself and writes a JSON result; the harness collects it into `results/`.

```bash
harness/run.py ios-sim conformance fixtures native startup lifecycle bridge river atlas storage throughput alerts --profile local --config Debug
```

```bash
harness/run.py android-emu conformance fixtures native startup lifecycle bridge river atlas storage throughput alerts --profile local
```

On a connected iPhone (Developer Mode on), build with your signing team and use the `ios-device` target:

```bash
DEVICE_ID=<udid> DEVELOPMENT_TEAM=<team> harness/build-ios-app.sh Release device
```

```bash
harness/run.py ios-device conformance fixtures native startup lifecycle bridge river atlas storage throughput alerts wasm_instances --profile local
```

```bash
harness/report.py
```

For the test-gateway profile, start the isolated gateway first and pass its key:

```bash
build/deps/freenet-core/target/release/examples/isolated_gateway --dir harness/.run/gateway --load fixtures/webapps/river --load fixtures/webapps/atlas --info harness/.run/gateway/info.json
```

The emulator reaches the Mac at `10.0.2.2`; a phone on the same Wi-Fi needs `--bind <Mac LAN address>`.

## Node data and its key

`NodeDirectories` keeps the node's files out of backups, because they hold the node's identity and two phones must not run as one node. A new phone starts a new node: export anything kept only in the node, such as a River identity, before moving.

`NodeDirectories.keyStore` keeps the key to the node's stored secrets in the iOS Keychain, or encrypted by the Android Keystore. Pass it to `MobileNode.withKeyStore`. A key file from an earlier version moves there on the first start. If the key cannot be read, the node does not start and `start` fails with `MobileError.SecretsKey`; it never makes a new key over existing secrets.

## Scenarios

| Scenario | Measures |
| --- | --- |
| `conformance` | Wasm backend conformance on every backend the target has, and refusal of the others |
| `fixtures` | Protocol fixtures against desktop: encodings, results, typed errors, cancellation, callback order |
| `native` | The Swift or Kotlin route against desktop, and large-record copying split by layer |
| `startup` | Process start to first frame, node start, stop and restart |
| `lifecycle` | Three stop and start cycles, each with a fresh session |
| `bridge` | The bundle page's checks and bridge round-trip time |
| `river`, `atlas` | Load timeline, peer traffic and memory with the app open |
| `resume` | Returning to River after another app (with `--during resume`) |
| `watch` | Peer count and traffic over time (with `--during wifi-toggle` or `offline` on Android) |
| `throughput` | Subscription updates per second |
| `alerts` | A page notification reaching the host's banner and the tap reaching the page |
| `wasm_instances` | Contracts stored until the device refuses, and the address space each takes |
| `transition` | Guided on the phone's screen: Wi-Fi off, a minute on cellular, Wi-Fi on; peers, traffic and path each second |
| `offline_start` | Guided: the node started in Airplane Mode, then again once back online |
| `cellular_start` | Guided: a fresh node start on cellular, through the carrier's NAT |
| `storage` | Store, cache and log sizes |
