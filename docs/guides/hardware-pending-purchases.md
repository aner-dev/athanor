# Hardware pending purchases — second factor / WebAuthn

Ranked by value for this homelab's identity plane (Authelia + WebAuthn). Prices are indicative and
rotate; the *category* is the durable part.

## Why hardware is on this list at all

TOTP already works and costs nothing. A hardware key adds two properties TOTP cannot:

1. **WebAuthn credentials cannot be phished**: the browser refuses to sign for an origin that is not
   the one the credential was registered against.
2. **It is the only option here that creates genuine factor separation.** The governing rule: *two
   factors mean two artifacts that do not fall together.* If the password and the TOTP secret live in
   the same KeePassXC database, then whoever obtains that database obtains both factors — against
   host compromise the second factor is worth zero. A **local TOTP app on the same Linux host does
   not fix this**: it is the same factor twice with an extra secret file to guard, i.e. negative
   ROI. A hardware key holds a private key that exists on no host at all, which is why its ROI is
   higher than any software rearrangement.

It also removes the phone dependency ("no quiero tener que DEPENDER del telefono").

Hardware keys need **no biometric**: user verification is a PIN, and touching the key is a presence
check. If biometrics are unwanted, a key is the cleanest answer — see
`docs/guides/identity-plane-second-factor.md`, section "Biometrics scope".

## Candidates

| Rank | Device | Approx. | Why it wins / what to know |
|------|--------|---------|----------------------------|
| 1 | **YubiKey 5 NFC (USB-A or USB-C)** | €55-70 | Two protocols in one device: FIDO2/WebAuthn **and** PIV (client certificates, SSH via PKCS#11). The de-facto standard, so every browser, `libfido2` and Authelia path is well trodden. NFC covers phone use. |
| 2 | **Token2 PIN+ Series** (e.g. PIN+ Key, USB-C) | €35-50 | Cheapest credible FIDO2 with a real PIN policy and decent supply in the EU. Good if two keys are wanted (primary + cold spare) without paying YubiKey prices twice. |
| 3 | **Nitrokey 3 / 3A NFC** | €50-90 | Open-source-friendly firmware lineage, USB-A/C, FIDO2. Choose when the principle (open firmware) matters more than ecosystem familiarity; check stock, it is often backordered. |
| 4 | YubiKey Security Key NFC (FIDO-only) | €25-30 | Same vendor, no PIV, no OTP. Right answer if the only goal is WebAuthn and cheap. |
| — | Platform authenticators (Touch ID, Windows Hello) | — | Not available on this Linux desktop. Nothing to buy. |

**Buy two of the same class** (primary + a spare kept offline). A single hardware key is a single
point of failure for the second factor, and Authelia lets you register several — the spare is what
prevents a lockout from becoming a project.

## Where the ROI lands first

- **GitHub**: it accepts passkeys. The correct order is passkey first, TOTP in KeePassXC kept as the
  fallback that travels with you.
- **Authelia / Longhorn**: the same key serves the homelab's `two-factor` surface, where the extra
  factor must not live on the laptop.
- **Recovery codes, printed or offline.** The step everyone skips, and the one that turns 2FA into a
  lockout. With a hardware key the recovery code becomes the real return path.

## Decision inputs before buying

1. **USB-A or USB-C** — depends on how the desktop and the phone are used day to day.
2. **NFC** — only worth the premium if a phone will be used as a second authenticator.
3. **PIV / smartcard** — YubiKey 5 only. Adds SSH keys and client certificates on the same device,
   which is a real gain for this repo's credential standard.
4. **Two units, not one** — the spare is the actual security measure.

## Not on this list

- A phone-authenticator workaround (Chrome "use this phone", KeePassXC virtual authenticator) —
  useful but fragile to document, and it reintroduces the phone dependency this purchase removes.
