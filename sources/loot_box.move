/// Module: loot_box_system::loot_box
/// 
/// A loot box system where players can purchase loot boxes using fungible tokens
/// and receive randomly generated in-game items (NFTs) with varying rarity levels.
/// 
/// The randomness is verifiable and tamper-proof using Sui's native on-chain randomness.
#[allow(duplicate_alias)]
module loot_box::loot_box {
    // ===== Imports =====
    use sui::balance;
    use sui::coin::{Self, Coin};
    use sui::dynamic_field;
    use sui::event;
    use sui::object;
    use sui::random::{Self, Random};
    use sui::transfer;
    use sui::tx_context;

    // ===== Error Codes =====
    /// Error when payment amount is insufficient
    const EInsufficientPayment: u64 = 0;
    #[allow(unused_const)]
    /// Error when caller is not the admin
    const ENotAdmin: u64 = 1;
    /// Error when rarity weights don't sum to 100
    const EInvalidWeights: u64 = 2;
    /// Error when withdrawal amount exceeds treasury balance
    const EInsufficientTreasury: u64 = 3;
    /// Error when price is zero
    const EInvalidPrice: u64 = 4;

    // ===== Constants =====
    /// Default price for a loot box (in token base units)
    const DEFAULT_LOOT_BOX_PRICE: u64 = 100;

    // Rarity tier constants
    const RARITY_COMMON: u8 = 0;
    const RARITY_RARE: u8 = 1;
    const RARITY_EPIC: u8 = 2;
    const RARITY_LEGENDARY: u8 = 3;

    // Default rarity weights (must sum to 100)
    const DEFAULT_COMMON_WEIGHT: u8 = 60;
    const DEFAULT_RARE_WEIGHT: u8 = 25;
    const DEFAULT_EPIC_WEIGHT: u8 = 12;
    const DEFAULT_LEGENDARY_WEIGHT: u8 = 3;

    /// Pity threshold: after this many non-Legendary opens, next is guaranteed Legendary
    const PITY_THRESHOLD: u64 = 30;

    // ===== Structs =====

    /// Per-user pity counter stored in dynamic fields on GameConfig
    public struct PityCounter has store {
        count: u64,
    }

    /// Global game statistics stored in dynamic field on GameConfig
    public struct GameStats has store {
        total_boxes_opened: u64,
        total_items_minted: u64,
    }

    /// Key for the stats dynamic field (singleton per GameConfig)
    public struct StatsKey has copy, drop, store {}

    /// Shared object storing game configuration
    /// Contains rarity weights, loot box price, and treasury
    public struct GameConfig<phantom T> has key {
        id: UID,
        /// Weight for Common rarity (0-100)
        common_weight: u8,
        /// Weight for Rare rarity (0-100)
        rare_weight: u8,
        /// Weight for Epic rarity (0-100)
        epic_weight: u8,
        /// Weight for Legendary rarity (0-100)
        legendary_weight: u8,
        /// Price to purchase one loot box
        loot_box_price: u64,
        /// Treasury collecting payments (Balance for space efficiency)
        treasury: balance::Balance<T>,
    }

    /// Capability granting admin privileges
    /// Holder can update game configuration
    public struct AdminCap has key, store {
        id: UID,
    }

    /// Owned object representing an unopened loot box
    /// Must be opened to receive a GameItem
    public struct LootBox has key, store {
        id: UID,
    }

    /// NFT representing an in-game item
    /// Has rarity tier and power level determined by randomness
    public struct GameItem has key, store {
        id: UID,
        /// Name of the item
        name: std::string::String,
        /// Rarity tier (0=Common, 1=Rare, 2=Epic, 3=Legendary)
        rarity: u8,
        /// Power level within the rarity's range
        power: u8,
    }

    // ===== Events =====

    /// Emitted when a loot box is opened
    public struct LootBoxOpened has copy, drop {
        item_id: ID,
        rarity: u8,
        power: u8,
        owner: address,
    }

    /// Emitted when a loot box is purchased
    public struct LootBoxPurchased has copy, drop {
        loot_box_id: ID,
        buyer: address,
        price: u64,
    }

    /// Emitted when admin updates rarity weights
    public struct RarityWeightsUpdated has copy, drop {
        common: u8,
        rare: u8,
        epic: u8,
        legendary: u8,
    }

    /// Emitted when admin updates loot box price
    public struct PriceUpdated has copy, drop {
        old_price: u64,
        new_price: u64,
    }

    /// Emitted when admin withdraws from treasury
    public struct TreasuryWithdrawn has copy, drop {
        amount: u64,
        recipient: address,
    }

    // ===== Public Functions =====

    /// Initialize the game with default configuration
    /// Creates a shared GameConfig and transfers AdminCap to the caller
    /// 
    /// # Type Parameters
    /// * `T` - The fungible token type used for payments
    /// 
    /// # Arguments
    /// * `ctx` - Transaction context
    #[allow(lint(self_transfer))]
    public fun init_game<T>(ctx: &mut tx_context::TxContext) {
        let mut config = GameConfig<T> {
            id: object::new(ctx),
            common_weight: DEFAULT_COMMON_WEIGHT,
            rare_weight: DEFAULT_RARE_WEIGHT,
            epic_weight: DEFAULT_EPIC_WEIGHT,
            legendary_weight: DEFAULT_LEGENDARY_WEIGHT,
            loot_box_price: DEFAULT_LOOT_BOX_PRICE,
            treasury: balance::zero<T>(),
        };
        dynamic_field::add(&mut config.id, StatsKey {}, GameStats {
            total_boxes_opened: 0,
            total_items_minted: 0,
        });
        transfer::share_object(config);

        let admin_cap = AdminCap {
            id: object::new(ctx),
        };
        transfer::transfer(admin_cap, tx_context::sender(ctx));
    }

    /// Purchase a loot box by paying the required token amount
    /// 
    /// # Type Parameters
    /// * `T` - The fungible token type used for payments
    /// 
    /// # Arguments
    /// * `config` - Shared GameConfig object
    /// * `payment` - Coin used for payment (must be >= loot_box_price)
    /// * `ctx` - Transaction context
    /// 
    /// # Returns
    /// * `LootBox` - An unopened loot box object
    public fun purchase_loot_box<T>(
        config: &mut GameConfig<T>,
        payment: Coin<T>,
        ctx: &mut tx_context::TxContext
    ): LootBox {
        assert!(coin::value(&payment) >= config.loot_box_price, EInsufficientPayment);
        balance::join(&mut config.treasury, coin::into_balance(payment));

        let loot_box = LootBox {
            id: object::new(ctx),
        };
        event::emit(LootBoxPurchased {
            loot_box_id: object::id(&loot_box),
            buyer: tx_context::sender(ctx),
            price: config.loot_box_price,
        });
        loot_box
    }

    /// Open a loot box and receive a random GameItem
    /// 
    /// IMPORTANT: This function MUST be marked as `entry` (not `public`) 
    /// to securely use on-chain randomness. This prevents the random value
    /// from being inspected by other functions before commitment.
    /// 
    /// BONUS: Pity system - after 30 loot boxes without Legendary, next is guaranteed Legendary.
    /// 
    /// # Type Parameters
    /// * `T` - The fungible token type used for payments
    /// 
    /// # Arguments
    /// * `config` - Shared GameConfig (mutable for pity counter updates)
    /// * `loot_box` - The loot box to open (will be destroyed)
    /// * `r` - The Random object from address 0x8
    /// * `ctx` - Transaction context
    entry fun open_loot_box<T>(
        config: &mut GameConfig<T>,
        loot_box: LootBox,
        r: &Random,
        ctx: &mut tx_context::TxContext
    ) {
        let sender = tx_context::sender(ctx);
        let rarity: u8;

        // Pity system: check if user has opened 30+ without Legendary
        let config_uid = &mut config.id;
        if (dynamic_field::exists_<address>(config_uid, sender)) {
            let counter = dynamic_field::borrow_mut<address, PityCounter>(config_uid, sender);
            if (counter.count >= PITY_THRESHOLD) {
                rarity = RARITY_LEGENDARY;
                counter.count = 0;
            } else {
                let mut gen = random::new_generator(r, ctx);
                let roll = random::generate_u8_in_range(&mut gen, 0, 99);
                rarity = determine_rarity(
                    roll,
                    config.common_weight,
                    config.rare_weight,
                    config.epic_weight,
                );
                if (rarity == RARITY_LEGENDARY) {
                    counter.count = 0;
                } else {
                    counter.count = counter.count + 1;
                };
            };
        } else {
            let mut gen = random::new_generator(r, ctx);
            let roll = random::generate_u8_in_range(&mut gen, 0, 99);
            rarity = determine_rarity(
                roll,
                config.common_weight,
                config.rare_weight,
                config.epic_weight,
            );
            if (rarity == RARITY_LEGENDARY) {
                dynamic_field::add(&mut config.id, sender, PityCounter { count: 0 });
            } else {
                dynamic_field::add(&mut config.id, sender, PityCounter { count: 1 });
            };
        };
        let (min_power, max_power) = get_power_range(rarity);
        let mut gen = random::new_generator(r, ctx);
        let power = random::generate_u8_in_range(&mut gen, min_power, max_power);

        let name = generate_item_name(rarity);
        let item = GameItem {
            id: object::new(ctx),
            name,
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

        // Update global stats
        let stats = dynamic_field::borrow_mut<StatsKey, GameStats>(&mut config.id, StatsKey {});
        stats.total_boxes_opened = stats.total_boxes_opened + 1;
        stats.total_items_minted = stats.total_items_minted + 1;

        transfer::public_transfer(item, tx_context::sender(ctx));
    }

    /// Get the stats of a GameItem
    /// 
    /// # Arguments
    /// * `item` - Reference to the GameItem
    /// 
    /// # Returns
    /// * `(String, u8, u8)` - Tuple of (name, rarity, power)
    public fun get_item_stats(item: &GameItem): (std::string::String, u8, u8) {
        (item.name, item.rarity, item.power)
    }

    /// Transfer a GameItem to another address
    /// 
    /// # Arguments
    /// * `item` - The GameItem to transfer
    /// * `recipient` - Address to receive the item
    public fun transfer_item(item: GameItem, recipient: address) {
        transfer::public_transfer(item, recipient);
    }

    /// Burn (destroy) an unwanted GameItem
    /// 
    /// # Arguments
    /// * `item` - The GameItem to destroy
    public fun burn_item(item: GameItem) {
        let GameItem { id, name: _name, rarity: _rarity, power: _power } = item;
        object::delete(id);
    }

    /// Update the rarity weights (admin only)
    /// 
    /// # Type Parameters
    /// * `T` - The fungible token type
    /// 
    /// # Arguments
    /// * `_admin` - AdminCap proving admin privileges
    /// * `config` - Mutable reference to GameConfig
    /// * `common` - New weight for Common rarity
    /// * `rare` - New weight for Rare rarity
    /// * `epic` - New weight for Epic rarity
    /// * `legendary` - New weight for Legendary rarity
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
        event::emit(RarityWeightsUpdated { common, rare, epic, legendary });
    }

    /// Update loot box price (admin only)
    public fun update_loot_box_price<T>(
        _admin: &AdminCap,
        config: &mut GameConfig<T>,
        new_price: u64
    ) {
        assert!(new_price > 0, EInvalidPrice);
        let old_price = config.loot_box_price;
        config.loot_box_price = new_price;
        event::emit(PriceUpdated { old_price, new_price });
    }

    /// Withdraw tokens from treasury (admin only)
    /// Returns a Coin that admin can split or transfer
    public fun withdraw_treasury<T>(
        _admin: &AdminCap,
        config: &mut GameConfig<T>,
        amount: u64,
        ctx: &mut tx_context::TxContext
    ): Coin<T> {
        let balance_val = balance::value(&config.treasury);
        assert!(amount <= balance_val, EInsufficientTreasury);
        let withdrawn = balance::split(&mut config.treasury, amount);
        event::emit(TreasuryWithdrawn {
            amount,
            recipient: tx_context::sender(ctx),
        });
        coin::from_balance(withdrawn, ctx)
    }

    // ===== Helper Functions =====

    /// Determine rarity tier based on random roll and weights
    /// 
    /// # Arguments
    /// * `roll` - Random number 0-99
    /// * `common_weight` - Weight for Common
    /// * `rare_weight` - Weight for Rare
    /// * `epic_weight` - Weight for Epic
    /// 
    /// # Returns
    /// * `u8` - Rarity tier constant
    fun determine_rarity(roll: u8, common_weight: u8, rare_weight: u8, epic_weight: u8): u8 {
        if (roll < common_weight) {
            RARITY_COMMON
        } else if (roll < common_weight + rare_weight) {
            RARITY_RARE
        } else if (roll < common_weight + rare_weight + epic_weight) {
            RARITY_EPIC
        } else {
            RARITY_LEGENDARY
        }
    }

    /// Generate item name based on rarity
    /// 
    /// # Arguments
    /// * `rarity` - The rarity tier
    /// 
    /// # Returns
    /// * `String` - Generated item name
    fun generate_item_name(rarity: u8): std::string::String {
        if (rarity == RARITY_COMMON) {
            std::string::utf8(b"Common Sword")
        } else if (rarity == RARITY_RARE) {
            std::string::utf8(b"Rare Blade")
        } else if (rarity == RARITY_EPIC) {
            std::string::utf8(b"Epic Weapon")
        } else {
            std::string::utf8(b"Legendary Artifact")
        }
    }

    /// Calculate power range based on rarity
    /// 
    /// # Arguments
    /// * `rarity` - The rarity tier
    /// 
    /// # Returns
    /// * `(u8, u8)` - Tuple of (min_power, max_power)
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

    // ===== Getter Functions =====

    /// Get the current loot box price
    public fun get_loot_box_price<T>(config: &GameConfig<T>): u64 {
        config.loot_box_price
    }

    /// Get all rarity weights
    public fun get_rarity_weights<T>(config: &GameConfig<T>): (u8, u8, u8, u8) {
        (config.common_weight, config.rare_weight, config.epic_weight, config.legendary_weight)
    }

    /// Get user's pity counter (boxes opened since last Legendary)
    /// Returns 0 if user has never opened a box or just got Legendary
    public fun get_pity_count<T>(config: &GameConfig<T>, user: address): u64 {
        if (dynamic_field::exists_<address>(&config.id, user)) {
            let counter = dynamic_field::borrow<address, PityCounter>(&config.id, user);
            counter.count
        } else {
            0
        }
    }

    /// Get treasury balance (admin or anyone can view)
    public fun get_treasury_balance<T>(config: &GameConfig<T>): u64 {
        balance::value(&config.treasury)
    }

    /// Get global game statistics
    public fun get_game_stats<T>(config: &GameConfig<T>): (u64, u64) {
        let stats = dynamic_field::borrow<StatsKey, GameStats>(&config.id, StatsKey {});
        (stats.total_boxes_opened, stats.total_items_minted)
    }

    // ===== Test Helpers =====

    #[test_only]
    /// Test boundary logic: roll 0-99 → rarity tier (weights must sum to 100)
    public fun determine_rarity_for_testing(
        roll: u8,
        common_weight: u8,
        rare_weight: u8,
        epic_weight: u8
    ): u8 {
        determine_rarity(roll, common_weight, rare_weight, epic_weight)
    }

    #[test_only]
    /// Set pity counter for a user (for testing pity system guarantee)
    public fun set_pity_count_for_testing<T>(config: &mut GameConfig<T>, user: address, count: u64) {
        let config_uid = &mut config.id;
        if (dynamic_field::exists_<address>(config_uid, user)) {
            let counter = dynamic_field::borrow_mut<address, PityCounter>(config_uid, user);
            counter.count = count;
        } else {
            dynamic_field::add(config_uid, user, PityCounter { count });
        };
    }

    #[test_only]
    /// Create a GameItem for testing (bypasses randomness)
    public fun create_test_item(
        name: std::string::String,
        rarity: u8,
        power: u8,
        ctx: &mut tx_context::TxContext
    ): GameItem {
        GameItem {
            id: object::new(ctx),
            name,
            rarity,
            power,
        }
    }
}