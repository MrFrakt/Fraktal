# Set up an HMI cluster

Several panels of one station can keep each other up to date: field notes with
their photos and videos, layouts, tiles, pictures, documents, texts and access
levels of the HMI. There is no server. The controller stores the list of panels;
the panels talk to each other directly over an encrypted connection.

This needs a controller that keeps the panel list: TwinCAT with Core 0.27 or later,
or a Siemens station whose root Unit
[calls the panel list service](../../../FraktalCore/PLC/Siemens/Starter/HAND_AUTHORING.md#add-an-optional-service).
The Siemens service has been tested on a simulated S7-1500 CPU. On other
controllers, [share a file](SHARE_A_CUSTOMIZATION.md).

## Before you start

- On TwinCAT, the composition root owns one `FB_PanelRegistry`, attached to its Units
  with `SetPanelRegistry`. On Siemens, the root Unit calls `FRK_UnitFramePanels`.
- The access policy asks for a level on `ACCESS_POLICY`. At `NONE` anybody on
  the network can add a panel; the Panels page warns about it.
- The panels reach each other on one TCP port (8447 unless you choose another),
  and each panel's firewall allows it.
- The controller's clock is right. *Last seen* times come from it.

## Add a panel

1. Log in as an Administrator on the panel and open **Settings → Panels**.
2. Switch **Cluster update** on.
3. Enter the name, address and port the other panels will use. The address found
   by itself is followed when it changes.
4. If this panel and the cluster changed the same thing, choose what to keep.
   Closing that form leaves the panel as it was, outside the cluster.

Repeat it on every panel. The list then shows each one as **Connected** with
**Same layouts**.

## Add the browsers

A browser takes part through its web gateway, so one switch counts for all
browsers of that gateway. The Windows installer prepares every gateway that has
a public address; see the
[gateway reference](../../../FraktalCore/HMI/gateway/DEPLOYMENT.md#hmi-cluster)
for Linux and for a site's own proxy.

1. Log in as an Administrator in the browser, open **Settings → Panels** and
   switch **Cluster update** on. Only a name is asked.
2. A browser opened later shows the gateway's layouts at once. What that browser
   had before stays in the revision history.

If both a panel and a browser publish while the gateway is away, open one
browser afterwards: it brings the two together.

## Day to day

- Publish as always; the others follow within seconds. A panel that was off
  catches up when it is back.
- Two panels that changed different things need nobody. When both changed the
  same thing, a strip asks for an Administrator, and one answer settles it on all
  panels.
- Notes are always kept from every side.
- While somebody edits a layout, changes from other panels wait.

## When something is wrong

| The page says | Do |
|---|---|
| Not reachable | check the address, the port and the panel's firewall |
| Key does not match | that panel was reinstalled: remove its row, then switch it on again there |
| Other HMI version | install the same HMI version on both |
| Changes wait for an administrator | choose on the panel that shows the strip |
| This panel was removed from the list | switch **Cluster update** off and on again if it should be back |

A panel that is gone for good is removed with **Remove panel** at any other one.

## Reference

- [Panels](../../HMI_CONTRACT.md#panels-core-3103)
- [Web HMI and gateway deployment](../WEB_HMI_GATEWAY_DEPLOYMENT.md)
