# Travel router

A travel router sends the traffic of each device behind it through your home
connection. The devices do not need Tailscale. This guide uses a GL.iNet router.

```mermaid
flowchart LR
    subgraph away [Away]
        laptop[Laptop] -- cable or Wi-Fi --- router[Travel router]
        router -- Wi-Fi --- hotel[Hotel Wi-Fi or phone hotspot]
    end
    subgraph home [Home]
        pc[Home PC, the exit node] -- cable --- homerouter[Home router]
    end
    router == Tailscale ==> pc
```

The thin lines are physical connections. The thick arrow is the Tailscale
connection, which goes through the internet. Traffic from the laptop follows the
arrow, then goes to the internet from the home router.

## What you need

- A home PC that is an exit node. See
  [Travel mode](../README.md#travel-mode).
- A cable from the home PC to the home router. Do not connect the home PC to the
  travel router. The travel router then sends the PC's traffic back to the PC,
  and the PC has no internet.
- A GL.iNet router that
  [supports Tailscale](https://docs.gl-inet.com/router/en/4/interface_guide/tailscale/),
  with firmware 4.9 or newer. Older firmware does not have IP Masquerading.

## Set up the router

1. Connect a laptop to the travel router, by its Wi-Fi or its LAN port. Open
   `http://192.168.8.1` and set an admin password.
2. Connect the travel router to the internet. Use a cable from the home router
   to its WAN port, or join your home Wi-Fi in **INTERNET → Repeater**.
3. In **SYSTEM → Upgrade**, make sure that the firmware is 4.9 or newer.
4. In **APPLICATIONS → Tailscale**, turn on Tailscale. Open the **Device Bind
   Link** and sign in with the account of the home PC.
5. On the [admin page](https://login.tailscale.com/admin/machines), disable key
   expiry for the travel router.
6. On the router's Tailscale page, turn on **IP Masquerading**. Then turn on
   **Custom Exit Node**, select the home PC and apply the change.
7. In **NETWORK → IPv6**, make sure that IPv6 is off. GL.iNet does not say if IP
   Masquerading includes IPv6.
8. Make sure that the WireGuard and OpenVPN clients of the router are off. They
   conflict with Tailscale.

If websites do not load after step 6, set a public DNS server such as `8.8.8.8`
in **NETWORK → DNS**. In firmware 4.11, the page is **DNS**.

## Test before you leave

Do this test at home. A phone hotspot takes the place of the hotel Wi-Fi.

1. On the phone, disconnect Tailscale and turn off Wi-Fi. Then turn on the
   hotspot. Some phones share their Wi-Fi connection through the hotspot, and
   the test is then not valid.
2. Remove the cable from the WAN port of the travel router. Join the hotspot in
   **INTERNET → Repeater**.
3. Connect a laptop without Tailscale to the travel router. Make sure that the
   gateway is `192.168.8.1`. On macOS:

    ```sh
    route -n get default | grep gateway
    ```

4. Find the public address of the laptop. The first command must show your home
   address, and the second command must fail.

    ```sh
    curl -4 --max-time 10 https://ifconfig.me
    curl -6 --max-time 10 https://ifconfig.me
    ```

5. On the home PC, run `travel_mode off`. The first `curl` command must now
   fail. If it shows an address, traffic does not go through the home PC.
6. On the home PC, run `travel_mode on`. The first `curl` command must show your
   home address again.
7. Restart the home PC and do not sign in. The first `curl` command must fail
   during the restart, then show your home address again.

> [!IMPORTANT]
> Do not ignore the gateway in step 3. A laptop that is still on your home Wi-Fi
> also shows your home address, so step 4 passes without the travel router.

## Use hotel Wi-Fi

These steps are not tested yet. They follow the
[GL.iNet instructions for login pages](https://docs.gl-inet.com/router/en/4/faq/connect_to_a_hotspot_with_captive_portal/),
which tell you to disable VPN connections but do not mention Tailscale.

1. In **INTERNET → Repeater**, select the hotel Wi-Fi. Turn on **Auto-Enable
   Login Mode for Public Hotspots**, then join.
2. Open a website and log in on the page of the hotel.
3. If the login page does not open, turn off Tailscale on the router and set its
   DNS mode to **Automatic**. Log in, then restore the two settings.
4. Run the first `curl` command of the test. Do not start work before it shows
   your home address.
