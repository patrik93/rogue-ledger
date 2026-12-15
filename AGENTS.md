## Release packaging

Create each new version archive at `releases/RogueLedger-<version>.zip`
relative to the project root. Create `releases/` if missing. Use the
version from `RogueLedger/RogueLedger.toc` and include only the
`RogueLedger/` folder at the archive root.

## Security and Privacy — Mandatory Constraints

Security and user privacy are fundamental project requirements.
All modules, diagnostics, tests and future features must comply
with these constraints.

### Prohibited Data Access

The addon must never intentionally access, collect, capture,
process, store, log, export or transmit:

- Account names or account identifiers.
- Login credentials or passwords.
- Email addresses.
- Battle.net account information.
- Real ID information.
- Authentication tokens or session identifiers.
- Authenticator information.
- Personal or financial information.
- IP addresses or network information.
- Operating system usernames.
- Computer or hardware identifiers.
- Clipboard contents.
- Keyboard input unrelated to explicit addon controls.
- Private messages or whispers.
- Guild chat, party chat or general chat conversations.
- Friends lists or social relationships.
- Other players' personal information.
- Data belonging to unrelated addons.

These restrictions apply even when debug mode is enabled.

### Data Minimization

Use an explicit allowlist of required gameplay information.

Permitted information includes:

- Equipped weapon information.
- Active temporary weapon enchantments.
- Poison item IDs, ranks, icons and inventory quantities.
- Poison duration and remaining charges.
- Pick Pocket spell activity.
- Relevant NPC identifiers and NPC names.
- Relevant loot amounts and item IDs.
- Relevant gameplay timestamps.
- Zone and subzone names.
- Aggregated pickpocket statistics.
- Addon configuration and UI preferences.

Do not collect information simply because the API exposes it.

### Character and Account Identification

- Do not retrieve account identifiers.
- Do not store character names as database keys.
- Do not store player GUIDs.
- Use SavedVariablesPerCharacter for character-specific data.
- Let the WoW client manage character data separation.
- Do not create persistent user fingerprints.
- Do not correlate identities across accounts.

### Currency Tracking

- Store only confirmed pickpocket income.
- Never persist the player's total wallet balance.
- If GetMoney() is required for verification, use its result
  temporarily in memory and discard it after verification.
- Never log absolute wallet balances.
- Never track unrelated financial transactions.
- Do not collect mailbox, auction house or trade information.

### Local-Only Operation

- The addon must operate entirely within the standard WoW
  addon environment.
- No external network communication.
- No telemetry.
- No analytics services.
- No remote logging.
- No external executables.
- No background services.
- No remote code execution.
- No external databases.
- No automatic data uploads.
- No automatic update mechanisms.
- No communication with external applications.
- No addon-to-addon communication unless explicitly approved
  as a future requirement.

### Chat and Communication

- Never send automatic chat messages.
- Never broadcast statistics.
- Never transmit data through addon communication channels.
- Never read or record private conversations.
- Only inspect relevant system-generated gameplay events.
- Extract only the required values from system messages.
- Never retain complete raw chat messages.
- Display addon notifications locally only.

### SavedVariables Security

- Use an explicit allowlist of permitted database fields.
- Never serialize arbitrary API responses.
- Never serialize entire event argument lists.
- Never store raw combat logs.
- Never store sensitive account or player identifiers.
- Never read or modify another addon's saved data.
- Keep diagnostic data separate from permanent statistics.
- Validate stored data before use.
- Document every persistent database field and its purpose.

### Debugging and Diagnostics

- Debug mode must be disabled by default.
- Debug mode must follow all privacy restrictions.
- Never implement unrestricted event logging.
- Never register all available game events for debugging.
- Log only explicitly approved event fields.
- Sanitize information before logging.
- Never log raw player GUIDs or player names.
- Never log credentials, chat contents or account information.
- Never log absolute wallet balances.
- Keep diagnostic logs in memory only.
- Limit diagnostic history to 500 sanitized entries.
- Provide a command to clear diagnostic information.
- Use synthetic data for automated tests.

### Code Security

- Do not use loadstring or dynamically execute arbitrary code.
- Do not implement arbitrary Lua execution through slash commands.
- Do not introduce obfuscated code.
- Do not introduce encoded executable payloads.
- Do not install third-party libraries without approval.
- Do not access files outside the project during development
  unless explicitly authorized.
- Do not request elevated operating system permissions.
- Do not modify the WoW client executable.
- Do not access game process memory.
- Use only supported WoW addon functionality.

### Security Review

Before completing any development milestone:

1. Review newly introduced API calls.
2. Review every registered game event.
3. Review all new SavedVariables fields.
4. Review all diagnostic output.
5. Verify that no sensitive information is captured.
6. Verify that no information is transmitted externally.
7. Verify that all collected information is necessary.
8. Add privacy regression tests where applicable.
9. Report any security or privacy concerns.

If a feature conflicts with these requirements, stop work
on that feature and explain the conflict.

Never weaken privacy restrictions merely to simplify
implementation or debugging.
