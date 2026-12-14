# ADR 0019: Extensions may reach a server the owner names, and POST to its declared read paths

- **Status:** Proposed
- **Date:** 2026-12-14
- **Enforced by:** planned: `ExtensionServerTests` (manifest rules, owner addresses, permitted URLs and read POSTs) and `ExtensionServerRunTests`; `ExtensionNetwork.permittedURL` stays the one gate for every fetch

## Context

Network extensions reach only hosts named in their manifest (exact names, https, default port), approved by the owner (docs/network-extensions.md). That fits public services. It can't fit self-hosted ones: a Home Assistant extension in the catalog has to reach each owner's own server, such as `https://abcd.ui.nabu.casa` or `https://ha.example.com:8123`, which no manifest can name.

The same extension needs to read the owner's devices compactly. Home Assistant's `GET /api/states` returns every entity with all its attributes and no filter; on a large install that passes the fetch helper's 512 KB cap and the module's 1 MiB request cap. `POST /api/template` renders a server-side template and can return only what the extension shows, but plan and render may only GET: only the action phase, which the owner starts, may POST.

Options considered:

- **Wildcard or owner-edited `hosts`.** Reuses the approval list, but a manifest that accepts any host weakens every extension's promise, and shared approvals would let another extension that declares the same name reach the owner's server.
- **Plaintext or LAN addresses.** Common for Home Assistant, but needs ATS exceptions in the fetch helper and macOS's Local Network prompt, and sends the token unencrypted. The owner reaches their server over https by name, so this waits.
- **GET only.** No exception to the POST rule, but installs past 512 KB can't list devices, and area names aren't available.
- **Declared read paths.** A manifest names exact paths on its owner server that plan and render may POST to. Volant can't know a path only reads; the owner approves the declaration with the extension, as with hosts.

## Decision

A list extension may declare up to two `servers`. The owner types each server's address when enabling the extension or in Settings: https, a host name (no IP literal, no credentials, path, query or fragment) and an optional port. That address is the owner's approval for that extension alone. It lives per-Mac in config.json `extensionServers`, never in `extensionHosts`, never synced, and is removed with the extension. Every request to the module carries the configured addresses as `servers`.

`ExtensionNetwork.permittedURL` also accepts a URL whose scheme, host and port match one of the extension's configured servers. A declared `secret` may bind to a server id instead of a `host`; the fetch helper adds it only to requests for that server's host and port.

A server may declare up to four `readPaths`: exact paths such as `/api/template`. In plan and render, and in widget runs, a fetch may POST a JSON body (at most 64 KiB) to a configured server only at one of those paths. The action phase keeps its rules and may POST to any path on a configured server.

Server declarations (ids, read paths, secret bindings) are part of the approval fingerprint; the owner's addresses are not, since they are the owner's own approval.

## Consequences

- Self-hosted services (Home Assistant first) can ship in the catalog, with the owner's address and token never in a manifest.
- A server's read paths can change state if the service treats them that way; Volant enforces the path, not its meaning. Catalog review checks that declared read paths only read.
- The owner's address is visible to the module, which needs it to build URLs. It isn't secret, but it is never logged.
- Plain http and LAN addresses still don't work; a later ADR can add them with the Local Network prompt.

See [extension servers](../extension-servers.md) for the design.
