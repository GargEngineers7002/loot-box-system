/// Module: loot_box_system::loot_box_tests
///
/// Test suite for the loot box system
#[test_only]
module loot_box::loot_box_tests {
    use sui::test_scenario as ts;
    use sui::coin;
    use sui::sui::SUI;
    use sui::random::Random;
    use loot_box::loot_box::{Self, GameConfig, AdminCap, LootBox, GameItem};
    use std::string;

    // ===== Test Constants =====
    const ADMIN: address = @0xAD;
    const PLAYER1: address = @0x1;
    const PLAYER2: address = @0x2;

    // ===== Test Cases =====

    #[test]
    /// Test: Game initialization creates GameConfig with correct defaults
    fun test_init_game() {
        let mut scenario = ts::begin(ADMIN);

        loot_box::init_game<SUI>(ts::ctx(&mut scenario));
        ts::next_tx(&mut scenario, ADMIN);

        let config = ts::take_shared<GameConfig<SUI>>(&scenario);
        let (common, rare, epic, legendary) = loot_box::get_rarity_weights(&config);
        assert!(common == 60, 0);
        assert!(rare == 25, 1);
        assert!(epic == 12, 2);
        assert!(legendary == 3, 3);
        ts::return_shared(config);

        let _admin_cap = ts::take_from_sender<AdminCap>(&scenario);
        ts::return_to_sender(&scenario,_admin_cap);

        ts::end(scenario);
    }

    #[test]
    /// Test: User can purchase a loot box with correct payment
    fun test_purchase_loot_box() {
        let mut scenario = ts::begin(ADMIN);

        loot_box::init_game<SUI>(ts::ctx(&mut scenario));
        ts::next_tx(&mut scenario, ADMIN);

        let mut config = ts::take_shared<GameConfig<SUI>>(&scenario);
        ts::next_tx(&mut scenario, PLAYER1);
        {
            let payment = coin::mint_for_testing<SUI>(200, ts::ctx(&mut scenario));
            let loot_box = loot_box::purchase_loot_box(&mut config, payment, ts::ctx(&mut scenario));
            transfer::public_transfer(loot_box, tx_context::sender(ts::ctx(&mut scenario)));
        };
        ts::return_shared(config);

        ts::next_tx(&mut scenario, PLAYER1);
        let _loot_box = ts::take_from_sender<LootBox>(&scenario);
        ts::return_to_sender(&scenario, _loot_box);

        ts::end(scenario);
    }

    #[test]
    #[expected_failure(abort_code = loot_box::EInsufficientPayment)]
    /// Test: Purchase fails with insufficient payment
    fun test_purchase_insufficient_payment() {
        let mut scenario = ts::begin(ADMIN);

        loot_box::init_game<SUI>(ts::ctx(&mut scenario));
        ts::next_tx(&mut scenario, ADMIN);

        let mut config = ts::take_shared<GameConfig<SUI>>(&scenario);
        ts::next_tx(&mut scenario, PLAYER1);
        {
            let payment = coin::mint_for_testing<SUI>(50, ts::ctx(&mut scenario));
            let loot_box = loot_box::purchase_loot_box(&mut config, payment, ts::ctx(&mut scenario));
            transfer::public_transfer(loot_box, tx_context::sender(ts::ctx(&mut scenario)));
        };
        ts::return_shared(config);
        ts::end(scenario);
    }

    #[test]
    /// Test: Loot box can be opened and produces valid GameItem
    fun test_open_loot_box() {
        let mut scenario = ts::begin(ADMIN);
        ts::create_system_objects(&mut scenario);

        // update_randomness_state_for_testing requires sender @0x0
        ts::next_tx(&mut scenario, @0x0);
        {
            let mut random_state = ts::take_shared<Random>(&scenario);
            random_state.update_randomness_state_for_testing(
                0,
                x"1F1F1F1F1F1F1F1F1F1F1F1F1F1F1F1F1F1F1F1F1F1F1F1F1F1F1F1F1F1F1F",
                ts::ctx(&mut scenario),
            );
            ts::return_shared(random_state);
        };

        ts::next_tx(&mut scenario, ADMIN);
        loot_box::init_game<SUI>(ts::ctx(&mut scenario));
        ts::next_tx(&mut scenario, ADMIN);

        let mut config = ts::take_shared<GameConfig<SUI>>(&scenario);
        ts::next_tx(&mut scenario, PLAYER1);
        {
            let payment = coin::mint_for_testing<SUI>(200, ts::ctx(&mut scenario));
            let loot_box = loot_box::purchase_loot_box(&mut config, payment, ts::ctx(&mut scenario));
            transfer::public_transfer(loot_box, tx_context::sender(ts::ctx(&mut scenario)));
        };
        ts::return_shared(config);

        ts::next_tx(&mut scenario, PLAYER1);
        let loot_box = ts::take_from_sender<LootBox>(&scenario);

        ts::next_tx(&mut scenario, PLAYER1);
        {
            let mut config = ts::take_shared<GameConfig<SUI>>(&scenario);
            let random = ts::take_shared<Random>(&scenario);
            loot_box::open_loot_box(&mut config, loot_box, &random, ts::ctx(&mut scenario));
            ts::return_shared(config);
            ts::return_shared(random);
        };

        ts::next_tx(&mut scenario, PLAYER1);
        let item = ts::take_from_sender<GameItem>(&scenario);
        let (name, rarity, power) = loot_box::get_item_stats(&item);
        assert!(string::length(&name) > 0, 0);
        assert!(rarity <= 3, 1);
        assert!(power >= 1 && power <= 50, 2);
        ts::return_to_sender(&scenario, item);

        ts::end(scenario);
    }

    #[test]
    /// Test: GameItem has correct stats based on rarity
    fun test_get_item_stats() {
        let mut scenario = ts::begin(PLAYER1);

        ts::next_tx(&mut scenario, PLAYER1);
        {
            let item = loot_box::create_test_item(
                string::utf8(b"Epic Weapon"),
                2,
                35,
                ts::ctx(&mut scenario),
            );
            transfer::public_transfer(item, tx_context::sender(ts::ctx(&mut scenario)));
        };

        ts::next_tx(&mut scenario, PLAYER1);
        let item = ts::take_from_sender<GameItem>(&scenario);
        let (name, rarity, power) = loot_box::get_item_stats(&item);
        assert!(string::length(&name) > 0, 0);
        assert!(rarity == 2, 1);
        assert!(power == 35, 2);
        ts::return_to_sender(&scenario, item);

        ts::end(scenario);
    }

    #[test]
    /// Test: Item can be transferred between addresses
    fun test_transfer_item() {
        let mut scenario = ts::begin(PLAYER1);

        ts::next_tx(&mut scenario, PLAYER1);
        {
            let item = loot_box::create_test_item(
                string::utf8(b"Rare Blade"),
                1,
                20,
                ts::ctx(&mut scenario),
            );
            transfer::public_transfer(item, tx_context::sender(ts::ctx(&mut scenario)));
        };

        ts::next_tx(&mut scenario, PLAYER1);
        let item = ts::take_from_sender<GameItem>(&scenario);
        loot_box::transfer_item(item, PLAYER2);

        ts::next_tx(&mut scenario, PLAYER2);
        {
            let _item = ts::take_from_sender<GameItem>(&scenario);
            ts::return_to_sender(&scenario, _item);
        };

        ts::end(scenario);
    }

    #[test]
    /// Test: Owner can burn their item
    fun test_burn_item() {
        let mut scenario = ts::begin(PLAYER1);

        ts::next_tx(&mut scenario, PLAYER1);
        {
            let item = loot_box::create_test_item(
                string::utf8(b"Common Sword"),
                0,
                5,
                ts::ctx(&mut scenario),
            );
            transfer::public_transfer(item, tx_context::sender(ts::ctx(&mut scenario)));
        };

        ts::next_tx(&mut scenario, PLAYER1);
        let item = ts::take_from_sender<GameItem>(&scenario);
        loot_box::burn_item(item);

        ts::end(scenario);
    }

    #[test]
    /// Test: Admin can update rarity weights
    fun test_update_rarity_weights() {
        let mut scenario = ts::begin(ADMIN);

        loot_box::init_game<SUI>(ts::ctx(&mut scenario));
        ts::next_tx(&mut scenario, ADMIN);

        let admin_cap = ts::take_from_sender<AdminCap>(&scenario);
        let mut config = ts::take_shared<GameConfig<SUI>>(&scenario);

        loot_box::update_rarity_weights(&admin_cap, &mut config, 50, 30, 15, 5);

        let (common, rare, epic, legendary) = loot_box::get_rarity_weights(&config);
        assert!(common == 50, 0);
        assert!(rare == 30, 1);
        assert!(epic == 15, 2);
        assert!(legendary == 5, 3);

        ts::return_shared(config);
        ts::return_to_sender(&scenario,admin_cap);

        ts::end(scenario);
    }

    #[test]
    /// Test: Admin can update loot box price
    fun test_update_loot_box_price() {
        let mut scenario = ts::begin(ADMIN);

        loot_box::init_game<SUI>(ts::ctx(&mut scenario));
        ts::next_tx(&mut scenario, ADMIN);

        let admin_cap = ts::take_from_sender<AdminCap>(&scenario);
        let mut config = ts::take_shared<GameConfig<SUI>>(&scenario);

        assert!(loot_box::get_loot_box_price(&config) == 100, 0);
        loot_box::update_loot_box_price(&admin_cap, &mut config, 250);
        assert!(loot_box::get_loot_box_price(&config) == 250, 1);

        ts::return_shared(config);
        ts::return_to_sender(&scenario, admin_cap);
        ts::end(scenario);
    }

    #[test]
    /// Test: Admin can withdraw from treasury
    fun test_withdraw_treasury() {
        let mut scenario = ts::begin(ADMIN);

        loot_box::init_game<SUI>(ts::ctx(&mut scenario));
        ts::next_tx(&mut scenario, ADMIN);

        let mut config = ts::take_shared<GameConfig<SUI>>(&scenario);
        ts::next_tx(&mut scenario, PLAYER1);
        {
            let payment = coin::mint_for_testing<SUI>(200, ts::ctx(&mut scenario));
            let loot_box = loot_box::purchase_loot_box(&mut config, payment, ts::ctx(&mut scenario));
            transfer::public_transfer(loot_box, tx_context::sender(ts::ctx(&mut scenario)));
        };
        ts::return_shared(config);

        ts::next_tx(&mut scenario, ADMIN);
        let admin_cap = ts::take_from_sender<AdminCap>(&scenario);
        let mut config = ts::take_shared<GameConfig<SUI>>(&scenario);

        assert!(loot_box::get_treasury_balance(&config) == 200, 0);
        let withdrawn = loot_box::withdraw_treasury(&admin_cap, &mut config, 150, ts::ctx(&mut scenario));
        assert!(coin::value(&withdrawn) == 150, 1);
        assert!(loot_box::get_treasury_balance(&config) == 50, 2);

        ts::return_shared(config);
        transfer::public_transfer(withdrawn, tx_context::sender(ts::ctx(&mut scenario)));
        ts::return_to_sender(&scenario, admin_cap);
        ts::end(scenario);
    }

    #[test]
    /// Test: Pity count and game stats are tracked correctly
    fun test_get_pity_count_and_stats() {
        let mut scenario = ts::begin(ADMIN);
        ts::create_system_objects(&mut scenario);

        ts::next_tx(&mut scenario, @0x0);
        {
            let mut random_state = ts::take_shared<Random>(&scenario);
            random_state.update_randomness_state_for_testing(
                0,
                x"1F1F1F1F1F1F1F1F1F1F1F1F1F1F1F1F1F1F1F1F1F1F1F1F1F1F1F1F1F1F1F",
                ts::ctx(&mut scenario),
            );
            ts::return_shared(random_state);
        };

        ts::next_tx(&mut scenario, ADMIN);
        loot_box::init_game<SUI>(ts::ctx(&mut scenario));
        ts::next_tx(&mut scenario, ADMIN);

        let mut config = ts::take_shared<GameConfig<SUI>>(&scenario);
        let (boxes_opened, items_minted) = loot_box::get_game_stats(&config);
        assert!(boxes_opened == 0, 0);
        assert!(items_minted == 0, 1);
        assert!(loot_box::get_pity_count(&config, PLAYER1) == 0, 2);

        ts::next_tx(&mut scenario, PLAYER1);
        {
            let payment = coin::mint_for_testing<SUI>(200, ts::ctx(&mut scenario));
            let loot_box = loot_box::purchase_loot_box(&mut config, payment, ts::ctx(&mut scenario));
            transfer::public_transfer(loot_box, tx_context::sender(ts::ctx(&mut scenario)));
        };
        ts::return_shared(config);

        ts::next_tx(&mut scenario, PLAYER1);
        let loot_box = ts::take_from_sender<LootBox>(&scenario);
        let mut config = ts::take_shared<GameConfig<SUI>>(&scenario);
        let random = ts::take_shared<Random>(&scenario);
        loot_box::open_loot_box(&mut config, loot_box, &random, ts::ctx(&mut scenario));
        ts::return_shared(config);
        ts::return_shared(random);

        ts::next_tx(&mut scenario, PLAYER1);
        let item = ts::take_from_sender<GameItem>(&scenario);
        let config = ts::take_shared<GameConfig<SUI>>(&scenario);
        let (boxes_opened, items_minted) = loot_box::get_game_stats(&config);
        assert!(boxes_opened == 1, 3);
        assert!(items_minted == 1, 4);
        let pity = loot_box::get_pity_count(&config, PLAYER1);
        assert!(pity <= 1, 5);
        ts::return_shared(config);
        ts::return_to_sender(&scenario, item);
        ts::end(scenario);
    }

    #[test]
    /// Test: Pity system guarantees Legendary after 30 non-Legendary opens
    fun test_pity_guarantees_legendary() {
        let mut scenario = ts::begin(ADMIN);
        ts::create_system_objects(&mut scenario);

        ts::next_tx(&mut scenario, @0x0);
        {
            let mut random_state = ts::take_shared<Random>(&scenario);
            random_state.update_randomness_state_for_testing(
                0,
                x"1F1F1F1F1F1F1F1F1F1F1F1F1F1F1F1F1F1F1F1F1F1F1F1F1F1F1F1F1F1F1F",
                ts::ctx(&mut scenario),
            );
            ts::return_shared(random_state);
        };

        ts::next_tx(&mut scenario, ADMIN);
        loot_box::init_game<SUI>(ts::ctx(&mut scenario));
        ts::next_tx(&mut scenario, ADMIN);

        let mut config = ts::take_shared<GameConfig<SUI>>(&scenario);
        loot_box::set_pity_count_for_testing(&mut config, PLAYER1, 30);
        ts::return_shared(config);

        ts::next_tx(&mut scenario, PLAYER1);
        {
            let payment = coin::mint_for_testing<SUI>(200, ts::ctx(&mut scenario));
            let mut config = ts::take_shared<GameConfig<SUI>>(&scenario);
            let loot_box = loot_box::purchase_loot_box(&mut config, payment, ts::ctx(&mut scenario));
            transfer::public_transfer(loot_box, tx_context::sender(ts::ctx(&mut scenario)));
            ts::return_shared(config);
        };

        ts::next_tx(&mut scenario, PLAYER1);
        let loot_box = ts::take_from_sender<LootBox>(&scenario);
        let mut config = ts::take_shared<GameConfig<SUI>>(&scenario);
        let random = ts::take_shared<Random>(&scenario);
        loot_box::open_loot_box(&mut config, loot_box, &random, ts::ctx(&mut scenario));
        ts::return_shared(config);
        ts::return_shared(random);

        ts::next_tx(&mut scenario, PLAYER1);
        let item = ts::take_from_sender<GameItem>(&scenario);
        let (_name, rarity, _power) = loot_box::get_item_stats(&item);
        assert!(rarity == 3, 0);
        ts::return_to_sender(&scenario, item);
        ts::end(scenario);
    }

    #[test]
    #[expected_failure(abort_code = loot_box::EInsufficientTreasury)]
    /// Test: Withdraw fails when amount exceeds treasury balance
    fun test_withdraw_exceeds_treasury() {
        let mut scenario = ts::begin(ADMIN);

        loot_box::init_game<SUI>(ts::ctx(&mut scenario));
        ts::next_tx(&mut scenario, ADMIN);

        let mut config = ts::take_shared<GameConfig<SUI>>(&scenario);
        ts::next_tx(&mut scenario, PLAYER1);
        {
            let payment = coin::mint_for_testing<SUI>(200, ts::ctx(&mut scenario));
            let loot_box = loot_box::purchase_loot_box(&mut config, payment, ts::ctx(&mut scenario));
            transfer::public_transfer(loot_box, tx_context::sender(ts::ctx(&mut scenario)));
        };
        ts::return_shared(config);

        ts::next_tx(&mut scenario, ADMIN);
        let admin_cap = ts::take_from_sender<AdminCap>(&scenario);
        let mut config = ts::take_shared<GameConfig<SUI>>(&scenario);

        let withdrawn = loot_box::withdraw_treasury(&admin_cap, &mut config, 500, ts::ctx(&mut scenario));
        transfer::public_transfer(withdrawn, tx_context::sender(ts::ctx(&mut scenario)));
        ts::return_shared(config);
        ts::return_to_sender(&scenario, admin_cap);
        ts::end(scenario);
    }

    #[test]
    /// Test: Rarity boundary logic (roll thresholds)
    fun test_rarity_boundaries() {
        let (common, rare, epic, _legendary) = (60u8, 25u8, 12u8, 3u8);

        assert!(loot_box::determine_rarity_for_testing(0, common, rare, epic) == 0, 0);
        assert!(loot_box::determine_rarity_for_testing(59, common, rare, epic) == 0, 1);
        assert!(loot_box::determine_rarity_for_testing(60, common, rare, epic) == 1, 2);
        assert!(loot_box::determine_rarity_for_testing(84, common, rare, epic) == 1, 3);
        assert!(loot_box::determine_rarity_for_testing(85, common, rare, epic) == 2, 4);
        assert!(loot_box::determine_rarity_for_testing(96, common, rare, epic) == 2, 5);
        assert!(loot_box::determine_rarity_for_testing(97, common, rare, epic) == 3, 6);
        assert!(loot_box::determine_rarity_for_testing(99, common, rare, epic) == 3, 7);
    }

    #[test]
    #[expected_failure(abort_code = loot_box::EInvalidPrice)]
    /// Test: Update price fails with zero
    fun test_update_price_invalid_zero() {
        let mut scenario = ts::begin(ADMIN);

        loot_box::init_game<SUI>(ts::ctx(&mut scenario));
        ts::next_tx(&mut scenario, ADMIN);

        let admin_cap = ts::take_from_sender<AdminCap>(&scenario);
        let mut config = ts::take_shared<GameConfig<SUI>>(&scenario);

        loot_box::update_loot_box_price(&admin_cap, &mut config, 0);
        ts::return_shared(config);
        ts::return_to_sender(&scenario, admin_cap);
        ts::end(scenario);
    }

    #[test]
    #[expected_failure(abort_code = loot_box::EInvalidWeights)]
    /// Test: Update fails if weights don't sum to 100
    fun test_update_weights_invalid_sum() {
        let mut scenario = ts::begin(ADMIN);

        loot_box::init_game<SUI>(ts::ctx(&mut scenario));
        ts::next_tx(&mut scenario, ADMIN);

        let admin_cap = ts::take_from_sender<AdminCap>(&scenario);
        let mut config = ts::take_shared<GameConfig<SUI>>(&scenario);

        loot_box::update_rarity_weights(&admin_cap, &mut config, 50, 30, 15, 10);
        ts::return_shared(config);
        ts::return_to_sender(&scenario, admin_cap);
        ts::end(scenario);
    }
}
