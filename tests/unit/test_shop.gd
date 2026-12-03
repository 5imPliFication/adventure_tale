extends TestCase

const SHOP_CHOICE := 6


func _in_shop(shop_id: String = "store") -> RunController:
	var rc := RunController.new(make_db())
	rc.start_new("fighter", "T", 1)  # 10 gold
	rc.run.current_event_id = "trap"
	if shop_id == "store":
		rc.choose(SHOP_CHOICE)
	else:
		rc.run.pending_shop = shop_id
		rc.run.phase = RunState.PHASE_OUTCOME
	rc.advance()
	return rc


func _entry(list: Array, item: String) -> Dictionary:
	for e: Dictionary in list:
		if e["item"] == item:
			return e
	return {}


func test_shop_opens_after_the_outcome() -> void:
	var rc := _in_shop()
	check(rc.in_shop(), "in shop")
	var view := rc.shop_view()
	check_eq(view["name"], "Store", "name")
	check_eq(_entry(view["buy"], "potion")["price"], 10, "price = value x 1.0")
	check_eq(_entry(view["buy"], "armor")["left"], 1, "limited stock")
	check_eq(_entry(view["buy"], "potion")["left"], -1, "unlimited stock")
	check(rc.choose(0).is_empty(), "no event choices in a shop")


func test_buy() -> void:
	var rc := _in_shop()
	check(rc.shop_buy("potion"), "bought")
	check_eq(rc.run.character.gold, 0, "paid 10")
	check_eq(rc.run.character.bag_count("potion"), 1, "in the bag")
	check(not rc.shop_buy("potion"), "can't afford another")
	check_eq(_entry(rc.shop_view()["buy"], "potion")["reason"], "Not enough gold", "reason shown")
	check(not rc.shop_buy("sword"), "not in stock")


func test_limited_stock_sells_out() -> void:
	var rc := _in_shop()
	rc.run.character.gold = 100
	check(rc.shop_buy("armor"), "bought armor")
	check(not rc.shop_buy("armor"), "sold out")
	check_eq(_entry(rc.shop_view()["buy"], "armor")["reason"], "Sold out", "reason shown")


func test_sell() -> void:
	var rc := _in_shop()
	rc.run.character.add_item("pelt", 2)
	check_eq(_entry(rc.shop_view()["sell"], "pelt")["price"], 3, "7 x 0.5, rounded down")
	check(rc.shop_sell("pelt"), "sold")
	check_eq(rc.run.character.gold, 13, "paid")
	check_eq(rc.run.character.bag_count("pelt"), 1, "one left")
	check(_entry(rc.shop_view()["sell"], "sword").is_empty(), "equipped sword not offered for sale")
	check(not rc.shop_sell("sword"), "can't sell equipped gear")


func test_picky_shop_only_buys_its_tags() -> void:
	var rc := _in_shop("furrier")
	rc.run.character.add_item("pelt")
	rc.run.character.add_item("charm")
	check_eq(_entry(rc.shop_view()["sell"], "pelt")["price"], 7, "pelts at full value")
	check(not _entry(rc.shop_view()["sell"], "charm")["enabled"], "won't buy junk")
	check(not rc.shop_sell("charm"), "sale refused")
	check_eq(_entry(rc.shop_view()["buy"], "potion")["price"], 15, "1.5x markup")


func test_leave_follows_next() -> void:
	var rc := _in_shop()
	rc.leave_shop()
	check(not rc.in_shop(), "left")
	check_eq(rc.run.current_event_id, "aftermath", "shop outcome's next")


func test_equip_works_in_shop_and_updates_view() -> void:
	var rc := _in_shop()
	rc.run.character.gold = 100
	var views: Array[Dictionary] = []
	rc.shop_updated.connect(func(v: Dictionary) -> void: views.append(v))
	rc.shop_buy("armor")
	check(rc.equip("armor"), "equip in shop")
	check(_entry(views[-1]["sell"], "armor").is_empty(), "equipped armor leaves the sell list")


func test_save_and_resume_in_shop() -> void:
	var a := _in_shop()
	a.run.character.gold = 100
	a.shop_buy("armor")
	var b := RunController.new(make_db())
	check(b.resume(RunState.from_dict(JSON.parse_string(JSON.stringify(a.to_save_data())))), "resumed")
	check(b.in_shop(), "still shopping")
	check_eq(_entry(b.shop_view()["buy"], "armor")["left"], 0, "stock remembered")


func test_validator_shop_rules() -> void:
	var db := make_db()
	db.shops["store"]["stock"].append("unobtainium")
	db.shops["furrier"]["buys"] = ["scales"]
	db.events["trap"]["choices"][SHOP_CHOICE]["outcome"]["shop"] = "nowhere"
	db.events["trap"]["choices"][4]["outcome"]["shop"] = "store"
	var v := ContentValidator.run(db)
	var errors := "\n".join(PackedStringArray(v.errors))
	check(errors.contains("unknown item 'unobtainium'"), "unknown stock item")
	check(errors.contains("unknown shop 'nowhere'"), "unknown shop")
	check(errors.contains("can't open a shop and start a fight"), "shop + combat")
	check("\n".join(PackedStringArray(v.warnings)).contains("no item has the tag 'scales'"), "unused tag")
