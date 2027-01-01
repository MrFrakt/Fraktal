# Talk to a device over TCP on Siemens

Many devices, such as screwdriver controllers, scales, scanners and cameras, talk in lines
of text over Ethernet. `FB_TcpTextChannel` in the runtime library is the connection to such a
device. It opens and closes the connection, sends one line and hands you each line that
comes back. It knows nothing about the device: what the lines mean belongs in your connector.

The CPU is always the client: it connects to the device. The connection needs nothing in the
network view of TIA Portal.

## Use it

1. Create one instance data block for each device, for example `WeigherTcp` of
   `FB_TcpTextChannel`, and one `ST_TextChannel` in the data of your station.
2. Set the address of the device:

   | Input | Set it to |
   |---|---|
   | `Address` | The IP address of the device, one number per element |
   | `Port` | The TCP port of the device |
   | `ConnectionId` | A number that no other connection in the CPU uses |
   | `InterfaceId` | The hardware identifier of the PROFINET interface. 64 is X1 of the CPU 1516 used in the tests. |
   | `LineEnd` | What ends a line you send: `'$R'`, `'$L'` or `'$R$L'`. The manual of the device says which. |

3. Call your connector, then the channel, in **every** scan:

   ```scl
   "Weigher"(Channel := "Station".WeigherChannel);
   "WeigherTcp"(Channel := "Station".WeigherChannel);
   ```

## What your connector does

| To | Write | And look at |
|---|---|---|
| Open | `OpenReq := TRUE` | `IsOpen` |
| Send a line | `Tx`, then `TxReq := TRUE` | The channel clears `TxReq` when it has taken the line |
| Read a line | `RxNew := FALSE` after you used `Rx` | `RxNew` |
| Close, or try again | `OpenReq := FALSE` for at least one scan, then TRUE | `IsOpen` |

```scl
IF #Channel.RxNew THEN
    #Answer := #Channel.Rx;
    #Channel.RxNew := FALSE;      // the next line can come
END_IF;
```

- **The channel never tries again on its own.** After a failure it waits until you clear
  `OpenReq`. Wait a moment before the next attempt, so a device that is off isn't
  asked in every scan.
- **An open connection doesn't prove that the device works.** If someone pulls the cable, the
  connection can look open for a long time. Ask the device something regularly and treat
  a missing answer as a lost link. `FB_LinkSupervisor` in the
  [screwdriver example](../../Examples/ScrewdriverDemo/README.md) does this.
- **No line gets lost while you are busy.** The channel hands over the next line only after you
  clear `RxNew`. Until then the device has to wait.
- **A received line may end** with a carriage return, a line feed or both, whatever `LineEnd` says.
- **A closed connection leaves nothing behind.** A half line, an unread line and a
  line not sent yet are dropped, so an old answer never reaches a new question.

## Limits

- An empty `Tx` with an empty `LineEnd` sends nothing.
- A line you send has up to 80 characters, a line you receive up to 254, without the line end.
- A longer received line sets `Fault`, and no more lines arrive. Close the connection to
  clear it.
- Text only: a protocol with binary data needs a channel of its own.
- The connection isn't encrypted. Keep such devices in the machine network.

## Example

[Worked example: a networked device](../../../../../Specification/Guides/Station/DEVICE_EXAMPLE.md)
explains a complete control module on this channel, with a simulated device that fills
the same `ST_TextChannel` for tests without a network.
