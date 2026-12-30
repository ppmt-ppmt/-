# Lesson Credit Ledger / 课时额度账本

A dependency-free MoonBit library for managing non-monetary, prepaid service units such as lessons, facility visits, or API usage credits. Each grant is a separate lot with an optional exclusive expiry day. Consumption allocates from the earliest expiry first and can be reversed against the original lots. All quantities are integers; there is no payment processing, user account management, database, or network dependency.

这是一个用 MoonBit 编写的可复用额度账本库，可用于课时、健身次数、软件服务额度等。它负责计算和记录额度的规则，不处理真实资金、学生个人信息或数据库。

## Run locally

Requires MoonBit toolchain (verified with moon 0.1.20261218 / moonc v1.0.0-rc3) and Node.js 22+ for the JavaScript demo.

```sh
git clone https://github.com/ppmt-ppmt/-.git lesson-credit-ledger
cd lesson-credit-ledger
moon check --target all --deny-warn
moon test --target all
moon build --target js
moon run --target js cmd/demo
```

Expected demonstration:
```text
Lesson: used 3 from spring-pack
Lesson: remaining 12
Passes: available 4, expired 2
Quota: restored 5, available 7
Storage: reloaded balance 3
Storage: restored 1, expired 2
```

## Interactive browser demo / 网页交互演示

[Open the live demo](https://ppmt-ppmt.github.io/-/) · [在线演示](https://ppmt-ppmt.github.io/-/)

The demo calls the **actual MoonBit ledger** through the JS backend. It starts with 10 expiring lessons plus 5 permanent lessons. Grant, consume, reverse, change the simulated day, check the original allocations and audit records, and export or import the versioned JSON. Failed operations keep the original ledger intact. The browser saves successful changes locally; no server, account, real student data, or payment processing is used.

Run from the repository root (MoonBit compiler >= 1.0.0-rc3, Node.js 22+):

```sh
bash scripts/build-web.sh
python3 -m http.server 8765 --directory dist
```

Visit `http://localhost:8765`, or open `dist/standalone.html` directly without a server. Browser storage is specific to the browser and origin; export JSON for backups. The demo is an example consumer of the reusable package, not a hosted multi-user management system.

To verify the JS boundary and UI event handling (Node.js 22.22.2+ on the 22.x line):

```sh
npm ci
npm test
```

The test-only `jsdom` dependency does not enter the MoonBit core library or the shipped browser demo. The MoonBit core retains zero external dependencies. The demo's JavaScript only renders state, validates input ranges and handles local storage; all credit allocation, dates, reversal and JSON history validation use the MoonBit library.

## Install the library from Mooncakes / 安装核心库

In an existing MoonBit module:

```sh
moon add ppmt-ppmt/lesson-credit-ledger@0.3.0
```

In the consuming package's `moon.pkg`:

```moonbit nocheck
///|
import {
  "ppmt-ppmt/lesson-credit-ledger" @ledger,
}
```

## API

Depend on module `ppmt-ppmt/lesson-credit-ledger` (the source repository and registry release are separate). Create a separate ledger per account. Example:

```moonbit nocheck
let l = @ledger.Ledger::new()
let _ = l.grant_at("package", 10, Some(30), 1)
let _ = l.consume("class-1", 3, 2)
let _ = l.balance(2) // Ok(7)
let _ = l.reverse("correction-1", "class-1", 3)
```

In a caller's moon.pkg, import the module as `@ledger`. All operational methods return `Result`; handle errors instead of discarding them as this brief illustration does. The executable in cmd/demo is a complete runnable example with explicit error handling.

| Method | Meaning |
|---|---|
| `new()` | Empty ledger; day starts at 0. |
| `grant(id, units, expiry)` | Grant at latest accepted day. |
| `grant_at(id, units, expiry, day)` | Add a new credit lot. |
| `consume(id, units, day)` | Spend active units, returning lot allocations; reject atomically if insufficient. |
| `reverse(id, consumption_id, day)` | One-time reversal of consumption, with restored and expired counts. |
| `balance(day)` | Active remaining units as of current or later day. |
| `summary(day, horizon)` | Available, expired-unused and expiring units; horizon in days. |
| `snapshot(day)` | Independent array of lots in original grant order. |
| `audit()` | Independent array of successful operations. |
| `receipt(consumption_id)` | Original allocations with reversal state, or None. |
| `export_json()` | Serialize validated successful commands into a versioned JSON string. |
| `Ledger::from_json(text)` | Rebuild a new ledger by replaying operations, or return a persistence error. |

## Rules and limitations

- Days are caller-supplied nonnegative integer day numbers, with no system clock. Expiry is exclusive: a lot with expiry 30 cannot be spent on day 30. No expiry means it is valid indefinitely.
- Finite expiration lots are spent first; equal expiry preserves grant order. Unsuccessful operations leave credits, identifiers and current day unchanged.
- Identifiers are unique across grants, consumption, and reversal. Quantities must be positive and total lifetime grants are bounded by Int32 maximum to avoid arithmetic overflow.
- Mutations cannot backdate before the latest successful mutation. Historical balance replay is not implemented; use audit for history. Snapshot queries do not advance the clock.
- Reversals restore the exact original active lots; expired allocations are reported but not restored. Duplicate reversal is rejected.
- Single-account and not thread-safe. The host is responsible for durably writing the JSON export (for instance, to a file, database, or browser storage). No automatic filesystem writes or authentication. Do not treat this library as a financial ledger.
- The demo and tests use synthetic records. No personal information or customer data is included.

## Save and restore / 账本导出与恢复

Save the JSON string after successful operations, then pass it to `Ledger::from_json` to recover the ledger. The export contains a version number and chronological commands rather than mutable balance totals. Recovery builds a fresh ledger using the same validation and earliest-expiry allocation logic, so a corrupt command fails without partially changing an existing ledger. The returned error identifies invalid data, an unsupported version, or the index of an invalid command/operation.

For example, grant 2 units expiring on day 3 and 4 permanent units on day 1; consume 3 on day 2. Export and restore the resulting balance of 3. If the consumption is reversed on day 3, only the 1 still-valid unit can be restored; the 2 expired units cannot be returned. The runnable demo and tests verify this example.

数据保存示例：先买2节体验课（第3天到期）和4节长期课，第2天使用3节后剩3节。退出前导出 JSON，再打开时恢复账本，第3天撤销原扣减只能恢复1节未过期课时。恢复过程也会检查重复编号、时间顺序和额度不足，错误数据不会覆盖已存在账本。

Version 1 is an application data format, not a signed record or tamper-proof financial audit. Protect stored data, handle errors, and keep backups in the host application.

## Testing

Public API and whitebox tests cover expiry boundaries, deterministic allocation, failed-mutation atomicity, repeated reversals, ID duplication, monotonic days, overflow, detached outputs, conservation, JSON reload, expiry-aware reversal after recovery, invalid operations, and Unicode record identifiers. The CI workflow checks, formats, builds and tests across available MoonBit backends, builds the web bundle, and runs the JavaScript boundary and UI integration tests.

## Development transparency

This is an original, AI-assisted development project. OpenAI ChatGPT assisted code, test and documentation generation. Actual incremental changes and their verification are recorded in Git. The participant should understand the API and independently author any event application required to be human-written. Competition acceptance and rewards are not guaranteed.

## License

Apache-2.0; see LICENSE. MoonBit project scaffolding follows the official MoonBit CLI template. No copied business code or third-party libraries are included.
