# Traffic Interception

Point Janus at Burp, mitmproxy or Charles and it sends **every TCP connection** from the emulator through your proxy, including apps that ignore Android's proxy setting.

```
 app ──► Android ──► emulator network stack ──► -http-proxy ──► Burp / mitmproxy ──► internet
          │                                         ▲
          └── system proxy (10.0.2.2) ──────────────┘   + QUIC blocked + CA trusted as system
```

| | Rooted | Stock |
|---|:---:|:---:|
| Every TCP connection proxied (even proxy-unaware apps) | ✅ | ✅ |
| Android system proxy set automatically | ✅ | ✅ |
| QUIC / HTTP/3 forced back to TCP | ✅ | — |
| Proxy CA trusted by **all** apps | ✅ | opt-in apps only |

## Set it up

1. Start your proxy, listening on your Mac (for example Burp on `127.0.0.1:8080`).
2. In Janus, open the proxy sheet, enter host and port, and save.
3. **Restart the emulator.** Capturing proxy-unaware apps is set at emulator launch.
4. Install your proxy's CA certificate from the proxy sheet. On the rooted emulator it becomes a trusted **system** certificate. Reboot when asked.

With MCP, an agent can do the same with `proxy_set` and `proxy_install_ca`.

## Notes

- On the rooted emulator, QUIC (UDP 443) is blocked so HTTP/3 clients fall back to TCP and show up in your proxy.
- The Android-level proxy and QUIC block don't survive a reboot. Janus re-applies them on every boot.
- Apps with certificate pinning still need a bypass (for example Frida or a pinning-bypass module).
