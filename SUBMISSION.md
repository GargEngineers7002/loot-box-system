# 🏆 Loot Box System - MoveFWD Hackathon Submission

## Submission Summary (4-Line)

This implementation provides a secure, fully on-chain loot box system using Sui's native randomness. The `open_loot_box` function is protected as an `entry` function to prevent reroll attacks. The system includes dynamic-field-based pity tracking, treasury management, admin controls, and 5 event types. 16 unit tests validate correctness, security constraints, and boundary cases.

---

## Executive Summary

A **production-grade loot box system** on Sui Move featuring verifiable on-chain randomness, a pity system, admin controls, treasury management, and comprehensive event emissions. Built for the Alkimi Hackathon Problem Statement #2 (Gaming).

---

## ✨ Key Differentiators

| Feature | Implementation |
|---------|----------------|
| **Secure Randomness** | `entry`-guarded `open_loot_box` with Sui's native `sui::random` |
| **Pity System** | Per-user counters via dynamic fields; Legendary guaranteed after 30 non-Legendary opens |
| **Admin Controls** | Price updates, rarity weights, treasury withdrawals |
| **Analytics** | Global stats (boxes opened, items minted), per-user pity count |
| **Events** | 5 event types for indexing and analytics |
| **Gas Efficiency** | `Balance` instead of `Coin` for treasury storage |

---

## 📋 API Reference

### Core Functions

| Function | Type | Description |
|----------|------|-------------|
| `init_game<T>()` | Public | One-time setup: GameConfig, AdminCap |
| `purchase_loot_box<T>()` | Public | Pay tokens → receive LootBox |
| `open_loot_box<T>()` | **Entry** | Open LootBox → receive random GameItem |
| `get_item_stats()` | Public | Returns (name, rarity, power) |
| `transfer_item()` | Public | Transfer GameItem to address |
| `burn_item()` | Public | Destroy GameItem |

### Admin Functions

| Function | Type | Description |
|----------|------|-------------|
| `update_rarity_weights<T>()` | Public | Set Common/Rare/Epic/Legendary weights (must sum to 100) |
| `update_loot_box_price<T>()` | Public | Change loot box price |
| `withdraw_treasury<T>()` | Public | Withdraw tokens from treasury |

### View Functions

| Function | Description |
|----------|-------------|
| `get_loot_box_price<T>()` | Current price |
| `get_rarity_weights<T>()` | (common, rare, epic, legendary) weights |
| `get_pity_count<T>()` | User's pity counter (0–30) |
| `get_treasury_balance<T>()` | Treasury balance |
| `get_game_stats<T>()` | (total_boxes_opened, total_items_minted) |

---

## 📡 Events

| Event | Fields |
|-------|--------|
| `LootBoxOpened` | item_id, rarity, power, owner |
| `LootBoxPurchased` | loot_box_id, buyer, price |
| `RarityWeightsUpdated` | common, rare, epic, legendary |
| `PriceUpdated` | old_price, new_price |
| `TreasuryWithdrawn` | amount, recipient |

---

## 🧪 Test Coverage

**16 unit tests** covering:

- ✅ Game initialization
- ✅ Purchase (success & insufficient payment)
- ✅ Open loot box with randomness
- ✅ Item stats, transfer, burn
- ✅ Admin: update weights, price, withdraw treasury
- ✅ Pity system guarantee (30 opens → Legendary)
- ✅ Pity count & global stats tracking
- ✅ Error cases: invalid weights, zero price, withdraw exceeds treasury
- ✅ Boundary test: rarity roll thresholds (59→Common, 60→Rare, 85→Epic, 97→Legendary)

```bash
sui move test
# Test result: OK. Total tests: 16; passed: 16; failed: 0
```

---

## 🚀 Quick Start

```bash
# Build
sui move build

# Test
sui move test

# Deploy (Testnet)
sui client publish --gas-budget 100000000
```

---

## 📁 Project Structure

```
loot_box/
├── Move.toml
├── sources/
│   └── loot_box.move      # Main module (~450 lines)
├── tests/
│   └── loot_box_tests.move # 16 tests
├── README.md
└── SUBMISSION.md          # This file
```

---

## 🔐 Security Considerations

1. **Entry function** – `open_loot_box` is `entry`-only; random values cannot be inspected before commitment
2. **Capability-based admin** – AdminCap required for privileged operations
3. **Input validation** – Weights must sum to 100; price must be > 0; treasury withdrawal bounded by balance
4. **No reentrancy** – Sui Move's object model prevents reentrancy by design

---

## 📊 Rarity Distribution (Default)

| Tier | Weight | Drop Rate | Power Range |
|------|--------|-----------|-------------|
| Common | 60 | 60% | 1–10 |
| Rare | 25 | 25% | 11–25 |
| Epic | 12 | 12% | 26–40 |
| Legendary | 3 | 3% | 41–50 |

---

*Built for MoveFWD Hackathon • Sui Move • Alkimi Problem Statement #2*
