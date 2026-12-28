# Install the HMI

Fraktal has no released HMI binaries yet: the HMI and the gateway are at their
0.1.0 source version. You build them from the `FraktalCore/HMI` folder. For the
guided Windows desktop and gateway setup wizard (`FraktalSetup.exe`), follow the
[Windows installer quick start](WINDOWS_QUICKSTART.md); otherwise choose one of
three ways to run the HMI.

| You want | Use | Talks to the PLC through |
|---|---|---|
| A panel or PC next to the machine | The native Windows HMI | ADS, OPC UA, the S7 Web API or read-only CIP, directly |
| Any browser on the plant network | The Web HMI served by the gateway | The gateway, which holds the PLC session |
| To develop or try the HMI | `flutter run` from source | Either of the above, or the built-in simulation |

## Prepare the build machine

1. Install the pinned Flutter SDK, 3.47.5. Use exactly this version: an older
   SDK cannot resolve the lockfile, and `flutter pub get` silently changes it.
2. For a Windows build, install Visual Studio with the **Desktop development
   with C++** workload, and turn on Windows **Developer Mode** (Settings,
   System, For developers). Flutter needs it to link its plugins.
3. In `FraktalCore/HMI`, fetch the packages with the lockfile enforced:

   ```
   flutter pub get --enforce-lockfile
   ```

## Native Windows HMI

To run it from source:

```
flutter run -d windows
```

To install it, build the Windows package. The gateway build in step 4 of the
[web gateway deployment guide](../WEB_HMI_GATEWAY_DEPLOYMENT.md#4-build-one-gateway--web-hmi-package)
also produces `build/gateway/installer/FraktalSetup.exe`. That installer offers
the native HMI, the gateway with the Web HMI, or both.

On first start the HMI opens its setup wizard; continue with
[Connect to a PLC](CONNECT.md).

## Web HMI through the gateway

The gateway serves the compiled Web HMI and the WebSocket it uses from one
origin, so no separate web server is needed. One gateway process serves one
PLC; a computer that serves several PLCs runs one gateway instance per PLC.
Follow the [web gateway deployment guide](../WEB_HMI_GATEWAY_DEPLOYMENT.md)
for the Windows installer, the Linux systemd package or the Docker container,
and the [gateway reference](../../../FraktalCore/HMI/gateway/DEPLOYMENT.md) for its
command-line options.

A browser on the gateway's own computer opens `http://127.0.0.1:8080/` (the
first instance's port). A browser on another computer must reach the gateway
through an authenticated HTTPS reverse proxy on the gateway's computer; see
[Security and write posture](SECURITY.md).

## Linux, Android and iOS

The source contains these targets, but none has been built or tested yet.
Read the [Linux and mobile build checklist](../HMI_LINUX_AND_MOBILE_TARGETS.md)
before a first device install. On Android and iOS only the S7 Web API and the
gateway connections are available.

## Check the installation

- The setup wizard opens on first start.
- With **Built-in simulation** selected, the plant overview shows Station A,
  Conveyor B and Packer C.
- With a PLC endpoint, the connection reaches **Live** and the wizard lists the
  PLC's root Units. A successful ping alone proves nothing.

## Reference

- [Connection bootstrap](../../HMI_CONTRACT.md#connection-bootstrap-fail-closed)
- [Platform routing](../../OPCUA_TRANSPORT.md#platform-routing): which
  transport each platform uses.
- [System requirements](../../COMPATIBILITY.md#requirements)
