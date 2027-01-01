# Text channel over TCP

`FB_TcpTextChannel` connects a PLC to one device that talks in text over TCP. It implements `I_ByteChannel`, so a connector works with it exactly as with the simulated channel.

It is a source file to copy, and not part of `Fraktal_Core`, because it needs Beckhoff's TF6310: with the function inside the library, every project would need the package.

## Use it

1. Install **TF6310 TCP/IP** on the engineering PC (library `Tc2_TcpIp`) and on the controller (the TCP/IP server). The controller needs the TF6310 licence.
2. Copy `FB_TcpTextChannel.TcPOU` into your project and add a reference to `Tc2_TcpIp`.
3. Declare the channel and give it to the connector. In the [screwdriver example](../ScrewdriverDemo/README.md), only the type of `Channel` in `MAIN` changes.

```iecst
Channel : FB_TcpTextChannel;
```

Nothing else is needed: the connector opens the channel, calls `Tick` on every scan and opens it again after a fault.

## What to know

- **Address:** an IPv4 address such as `192.168.0.10`, without leading zeros. Anything else is refused, because the socket call looks up no names.
- **Sending:** one text of up to 255 characters at a time. `Send` returns `FALSE` while the previous one is still on its way. The channel adds no line end.
- **Receiving:** `Poll` appends what arrived. Nothing is lost when the connector is slow: the channel fetches more only when its buffer is empty, and TCP makes the device wait. Text arrives in pieces of any size, so the connector must look for the line end.
- **After `Close` or a fault** `Poll` returns nothing more: text that was not collected belongs to the connection before.
- **Faults:** a refused, ended or broken connection gives the state `FAULT`, and `LastError` holds the number from `Tc2_TcpIp`. A pulled cable gives no fault by itself: the connector must ask the device regularly, as the screwdriver connector does.
- **Binary data:** not supported. NUL bytes are dropped.
- **No encryption.** Keep the device in the machine's own network.

## Test it

`TcpChannelTests.slnx` runs 17 tests against [`device.py`](../../../Siemens/Tests/TextChannel/device.py), a socket server in Python that shares no code with the PLC. It is the same device that tests the Siemens channel.

1. Use an isolated test runtime with TF6310, on the same computer as the script.
2. Start the device:

   ```text
   python FraktalCore/PLC/Siemens/Tests/TextChannel/device.py 127.0.0.1
   ```

3. Activate and start `TcpChannelTests` as [described for the other tests](../../../../../Specification/Guides/TWINCAT_XAE_WORKFLOW.md).
