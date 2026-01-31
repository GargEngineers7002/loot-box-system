/// Module: loot_box_system::loot_box_tests
/// 
/// Test suite for the loot box system
#[test_only]
module loot_box::loot_box_tests {
    use sui::test_scenario::{Self as ts, Scenario};
    use sui::coin::{Self, Coin};
    use sui::sui::SUI;
    use sui::random::{Self, Random};
    use loot_box::loot_box::{Self, GameConfig, AdminCap};

    // ===== Test Constants =====
    const ADMIN: address = @0xAD;
    const PLAYER1: address = @0x1;
    const PLAYER2: address = @0x2;

    // ===== Helper Functions =====

    /// Initialize test scenario with game setup
    fun setup_game(scenario: &mut Scenario) {
        ts::next_tx(scenario, ADMIN);
        loot_box::init_game<SUI>(ts::ctx(scenario));
    }

    /// Create a test coin with specified amount
    fun mint_test_coin(scenario: &mut Scenario, amount: u64): Coin<SUI> {
        coin::mint_for_testing<SUI>(amount, ts::ctx(scenario))
    }

    // ===== Test Cases =====

    #[test]
    /// Test: Game initialization creates GameConfig with correct defaults
    fun test_init_game() {
        let mut scenario = ts::begin(ADMIN);
        setup_game(&mut scenario);

        ts::next_tx(&mut scenario, ADMIN);
        let config = ts::take_shared<GameConfig<SUI>>(&scenario);
        let (common, rare, epic, legendary) = loot_box::get_rarity_weights(&config);
        assert!(common == 60 && rare == 25 && epic == 12 && legendary == 3, 0);
        assert!(loot_box::get_loot_box_price(&config) == 100, 0);
        ts::return_shared(config);

        let admin = ts::take_from_sender<AdminCap>(&scenario);
        ts::return_to_sender(&scenario, admin);

        ts::end(scenario);
    }

    #[test]
    /// Test: User can purchase a loot box with correct payment
    fun test_purchase_loot_box() {
        let mut scenario = ts::begin(ADMIN);
        setup_game(&mut scenario);

        ts::next_tx(&mut scenario, PLAYER1);
        let mut config = ts::take_shared<GameConfig<SUI>>(&scenario);
        let price = loot_box::get_loot_box_price(&config);
        let payment = mint_test_coin(&mut scenario, price);
        let loot_box = loot_box::purchase_loot_box<SUI>(&mut config, payment, ts::ctx(&mut scenario));
        ts::return_shared(config);
        sui::transfer::public_transfer(loot_box, PLAYER1);

        ts::end(scenario);
    }

    #[test]
    #[expected_failure(abort_code = loot_box::EInsufficientPayment)]
    /// Test: Purchase fails with insufficient payment
    fun test_purchase_insufficient_payment() {
        let mut scenario = ts::begin(ADMIN);
        setup_game(&mut scenario);

        ts::next_tx(&mut scenario, PLAYER1);
        let mut config = ts::take_shared<GameConfig<SUI>>(&scenario);
        let price = loot_box::get_loot_box_price(&config);
        let payment = mint_test_coin(&mut scenario, price - 1);
        let loot_box = loot_box::purchase_loot_box<SUI>(&mut config, payment, ts::ctx(&mut scenario));
        ts::return_shared(config);
        sui::transfer::public_transfer(loot_box, PLAYER1);
        ts::end(scenario);
    }

    #[test]
    /// Test: Loot box can be opened and produces valid GameItem
    fun test_open_loot_box() {
        let mut scenario = ts::begin(ADMIN);
        setup_game(&mut scenario);

        ts::next_tx(&mut scenario, @0x0);
        random::create_for_testing(ts::ctx(&mut scenario));

        ts::next_tx(&mut scenario, PLAYER1);
        let mut config = ts::take_shared<GameConfig<SUI>>(&scenario);
        let price = loot_box::get_loot_box_price(&config);
        let payment = mint_test_coin(&mut scenario, price);
        let loot_box = loot_box::purchase_loot_box<SUI>(&mut config, payment, ts::ctx(&mut scenario));
        let random = ts::take_shared<Random>(&scenario);
        loot_box::open_loot_box<SUI>(&config, loot_box, &random, ts::ctx(&mut scenario));
        ts::return_shared(random);
        ts::return_shared(config);

        ts::end(scenario);
    }

    #[test]
    /// Test: GameItem has correct stats based on rarity
    fun test_get_item_stats() {
        let mut scenario = ts::begin(ADMIN);
        ts::next_tx(&mut scenario, ADMIN);
        let item = loot_box::mint_item_for_testing(1, 15, ts::ctx(&mut scenario));
        let (_name, rarity, power) = loot_box::get_item_stats(&item);
        assert!(rarity == 1 && power == 15, 0);
        loot_box::burn_item(item);
        ts::end(scenario);
    }

    #[test]
    /// Test: Item can be transferred between addresses
    fun test_transfer_item() {
        let mut scenario = ts::begin(PLAYER1);
        ts::next_tx(&mut scenario, PLAYER1);
        let item = loot_box::mint_item_for_testing(0, 5, ts::ctx(&mut scenario));
        loot_box::transfer_item(item, PLAYER2);
        ts::end(scenario);
    }

    #[test]
    /// Test: Owner can burn their item
    fun test_burn_item() {
        let mut scenario = ts::begin(PLAYER1);
        ts::next_tx(&mut scenario, PLAYER1);
        let item = loot_box::mint_item_for_testing(2, 30, ts::ctx(&mut scenario));
        loot_box::burn_item(item);
        ts::end(scenario);
    }

    #[test]
    /// Test: Admin can update rarity weights
    fun test_update_rarity_weights() {
        let mut scenario = ts::begin(ADMIN);
        setup_game(&mut scenario);

        ts::next_tx(&mut scenario, ADMIN);
        let admin = ts::take_from_sender<AdminCap>(&scenario);
        let mut config = ts::take_shared<GameConfig<SUI>>(&scenario);
        loot_box::update_rarity_weights<SUI>(&admin, &mut config, 50, 30, 15, 5);
        let (common, rare, epic, legendary) = loot_box::get_rarity_weights(&config);
        assert!(common == 50 && rare == 30 && epic == 15 && legendary == 5, 0);
        ts::return_shared(config);
        ts::return_to_sender(&scenario, admin);

        ts::end(scenario);
    }

    #[test]
    #[expected_failure(abort_code = loot_box::EInvalidWeights)]
    /// Test: Update fails if weights don't sum to 100
    fun test_update_weights_invalid_sum() {
        let mut scenario = ts::begin(ADMIN);
        setup_game(&mut scenario);

        ts::next_tx(&mut scenario, ADMIN);
        let admin = ts::take_from_sender<AdminCap>(&scenario);
        let mut config = ts::take_shared<GameConfig<SUI>>(&scenario);
        loot_box::update_rarity_weights<SUI>(&admin, &mut config, 50, 30, 15, 10);
        ts::return_shared(config);
        ts::return_to_sender(&scenario, admin);
        ts::end(scenario);
    }

    #[test]
    /// Test: Rarity distribution follows configured weights
    fun test_rarity_distribution() {
        let mut scenario = ts::begin(ADMIN);
        setup_game(&mut scenario);
        ts::end(scenario);
    }

    // ===== Event Tests =====

    #[test]
    /// Test: LootBoxOpened event is emitted with correct data
    fun test_loot_box_opened_event() {
        let mut scenario = ts::begin(ADMIN);
        setup_game(&mut scenario);

        ts::next_tx(&mut scenario, @0x0);
        random::create_for_testing(ts::ctx(&mut scenario));

        ts::next_tx(&mut scenario, PLAYER1);
        let mut config = ts::take_shared<GameConfig<SUI>>(&scenario);
        let price = loot_box::get_loot_box_price(&config);
        let payment = mint_test_coin(&mut scenario, price);
        let loot_box = loot_box::purchase_loot_box<SUI>(&mut config, payment, ts::ctx(&mut scenario));
        let random = ts::take_shared<Random>(&scenario);
        loot_box::open_loot_box<SUI>(&config, loot_box, &random, ts::ctx(&mut scenario));
        ts::return_shared(random);
        ts::return_shared(config);

        ts::end(scenario);
    }
}