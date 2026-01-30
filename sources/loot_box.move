#[allow(
    duplicate_alias,
    unused_const,
    lint(coin_field),
    lint(self_transfer),
    lint(custom_state_change)
)]
module loot_box::loot_box {

    /* ================= Imports ================= */

    use sui::coin::{Self, Coin};
    use sui::event;
    use sui::random::{Self, Random};
    use sui::transfer;
    use sui::object;
    use sui::tx_context::TxContext;
    use std::string;

    /* ================= Errors ================= */

    const EInsufficientPayment: u64 = 0;
    const EInvalidWeights: u64 = 2;

    /* ================= Constants ================= */

    const DEFAULT_LOOT_BOX_PRICE: u64 = 100;

    const RARITY_COMMON: u8 = 0;
    const RARITY_RARE: u8 = 1;
    const RARITY_EPIC: u8 = 2;
    const RARITY_LEGENDARY: u8 = 3;

    const DEFAULT_COMMON_WEIGHT: u8 = 60;
    const DEFAULT_RARE_WEIGHT: u8 = 25;
    const DEFAULT_EPIC_WEIGHT: u8 = 12;
    const DEFAULT_LEGENDARY_WEIGHT: u8 = 3;

    /* ================= Structs ================= */

    /// Shared configuration for the game
    public struct GameConfig<phantom T> has key {
        id: UID,
        common_weight: u8,
        rare_weight: u8,
        epic_weight: u8,
        legendary_weight: u8,
        loot_box_price: u64,
        treasury: Coin<T>,
    }

    /// Admin capability
    public struct AdminCap has key, store {
        id: UID,
    }

    /// Unopened loot box
    public struct LootBox has key, store {
        id: UID,
    }

    /// NFT game item
    public struct GameItem has key, store {
        id: UID,
        name: string::String,
        rarity: u8,
        power: u8,
    }

    /* ================= Events ================= */

    public struct LootBoxOpened has copy, drop {
        item_id: ID,
        rarity: u8,
        power: u8,
        owner: address,
    }

    /* ================= Initialization ================= */

    /// Initializes the game and creates shared config + admin cap
    public fun init_game<T>(ctx: &mut TxContext) {
        let treasury = coin::zero<T>(ctx);

        let config = GameConfig<T> {
            id: object::new(ctx),
            common_weight: DEFAULT_COMMON_WEIGHT,
            rare_weight: DEFAULT_RARE_WEIGHT,
            epic_weight: DEFAULT_EPIC_WEIGHT,
            legendary_weight: DEFAULT_LEGENDARY_WEIGHT,
            loot_box_price: DEFAULT_LOOT_BOX_PRICE,
            treasury,
        };

        transfer::share_object(config);

        let admin = AdminCap { id: object::new(ctx) };
        transfer::transfer(admin, tx_context::sender(ctx));
    }

    /* ================= Purchase ================= */

    /// Purchase a loot box by paying tokens
    public fun purchase_loot_box<T>(
        config: &mut GameConfig<T>,
        payment: Coin<T>,
        ctx: &mut TxContext
    ): LootBox {
        let value = coin::value(&payment);
        assert!(value >= config.loot_box_price, EInsufficientPayment);

        coin::join(&mut config.treasury, payment);

        LootBox {
            id: object::new(ctx),
        }
    }

    /* ================= Open Loot Box ================= */

    /// Opens a loot box using secure on-chain randomness
    entry fun open_loot_box<T>(
        config: &GameConfig<T>,
        loot_box: LootBox,
        r: &Random,
        ctx: &mut TxContext
    ) {
        let mut gen = random::new_generator(r, ctx);
        let roll = random::generate_u8_in_range(&mut gen, 0, 99);

        let rarity = determine_rarity(
            roll,
            config.common_weight,
            config.rare_weight,
            config.epic_weight,
        );

        let (min_p, max_p) = get_power_range(rarity);
        let power = random::generate_u8_in_range(&mut gen, min_p, max_p);

        let item = GameItem {
            id: object::new(ctx),
            name: generate_item_name(rarity),
            rarity,
            power,
        };

        event::emit(LootBoxOpened {
            item_id: object::id(&item),
            rarity,
            power,
            owner: tx_context::sender(ctx),
        });

        let LootBox { id } = loot_box;
        object::delete(id);

        transfer::transfer(item, tx_context::sender(ctx));
    }

    /* ================= Utility ================= */

    public fun get_item_stats(item: &GameItem): (string::String, u8, u8) {
        (item.name, item.rarity, item.power)
    }

    public fun transfer_item(item: GameItem, recipient: address) {
        transfer::transfer(item, recipient);
    }

    public fun burn_item(item: GameItem) {
        let GameItem { id, name: _, rarity: _, power: _ } = item;
        object::delete(id);
    }

    public fun update_rarity_weights<T>(
        _admin: &AdminCap,
        config: &mut GameConfig<T>,
        common: u8,
        rare: u8,
        epic: u8,
        legendary: u8
    ) {
        assert!(common + rare + epic + legendary == 100, EInvalidWeights);

        config.common_weight = common;
        config.rare_weight = rare;
        config.epic_weight = epic;
        config.legendary_weight = legendary;
    }

    /* ================= Helpers ================= */

    fun determine_rarity(roll: u8, c: u8, r: u8, e: u8): u8 {
        if (roll < c) {
            RARITY_COMMON
        } else if (roll < c + r) {
            RARITY_RARE
        } else if (roll < c + r + e) {
            RARITY_EPIC
        } else {
            RARITY_LEGENDARY
        }
    }

    fun generate_item_name(rarity: u8): string::String {
        if (rarity == RARITY_COMMON) {
            string::utf8(b"Common Sword")
        } else if (rarity == RARITY_RARE) {
            string::utf8(b"Rare Blade")
        } else if (rarity == RARITY_EPIC) {
            string::utf8(b"Epic Weapon")
        } else {
            string::utf8(b"Legendary Artifact")
        }
    }

    fun get_power_range(rarity: u8): (u8, u8) {
        if (rarity == RARITY_COMMON) {
            (1, 10)
        } else if (rarity == RARITY_RARE) {
            (11, 25)
        } else if (rarity == RARITY_EPIC) {
            (26, 40)
        } else {
            (41, 50)
        }
    }
}
