# Playing co-op

A host can play with up to three guests. Use the same build on all four machines.
The host chooses the arena. Every guest needs that arena unlocked.

## Same network (zero setup)

The host opens Play → Co-op, picks a class, and presses Host. Copy the code or
share the host's local address (for example 192.168.88.2:7777). Each guest opens
Play → Co-op, picks their own class, pastes the code or enters the address, and
presses Join. The host presses Start.

## Different networks (host installs one small program)

Most home connections in New Zealand sit behind the internet provider's own
address sharing (CGNAT). That means the router cannot open a port to you, no
matter what you configure — a port forward is impossible. The fix is a tunnel:
the game traffic goes out to a public relay that the host's machine keeps open,
and the guests connect to the relay's address. **Only the host installs
anything.**

1. Install the playit agent once: <https://playit.gg/download>. Make a free
   account when it offers to run the agent.
2. In the playit web page (or its tray menu) create a **Minecraft Java / UDP**
   style tunnel ending at `127.0.0.1` port `7777`. Any "UDP" tunnel works; the
   game speaks raw UDP.
3. The agent shows the public address it gave you, something like
   `something.playit.gg:12345`. Write it down.
4. Start the game, `Co-op` → pick a class → `Host` → `Start`, and send the
   `something.playit.gg:12345` address to your guests however you like (Discord,
   text, voice).
5. Each guest opens `Co-op` → picks a class → types that address into
   `Address` → `Join`. They install nothing.

If the agent's address changes after a reboot, send the friend the new one — the
tunnel name is fixed to your account, so it usually stays the same.

### Is a port forward possible at all?

Run this in PowerShell and look at the second and third hops:

```powershell
tracert -d 1.1.1.1
```

If either hop starts with `100.6`, `100.7`, … up to `100.127`, the provider is
sharing addresses and only a tunnel (or asking them for a public IPv4) will
work. Hops showing `10.x`, `172.16–31.x` or `192.168.x` are ordinary home
routers, and a normal port forward on UDP 7777 can work instead.
