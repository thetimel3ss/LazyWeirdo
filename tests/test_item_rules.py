"""Exercise item rules with mocked WoW APIs using the system Lua library."""
import ctypes
import ctypes.util
from pathlib import Path

source = (Path(__file__).resolve().parents[1] / 'LazyWeirdo.lua').read_text()
lib = ctypes.CDLL(ctypes.util.find_library('lua5.4'))
lib.luaL_newstate.restype = ctypes.c_void_p
lib.luaL_openlibs.argtypes = [ctypes.c_void_p]
lib.luaL_loadstring.argtypes = [ctypes.c_void_p, ctypes.c_char_p]
lib.lua_pcallk.argtypes = [ctypes.c_void_p, ctypes.c_int, ctypes.c_int, ctypes.c_int, ctypes.c_longlong, ctypes.c_void_p]
lib.lua_tolstring.argtypes = [ctypes.c_void_p, ctypes.c_int, ctypes.c_void_p]
lib.lua_tolstring.restype = ctypes.c_char_p
lib.lua_close.argtypes = [ctypes.c_void_p]
state = lib.luaL_newstate()
lib.luaL_openlibs(state)


def run(code, execute=True):
    result = lib.luaL_loadstring(state, code.encode())
    if not result and execute:
        result = lib.lua_pcallk(state, 0, 0, 0, 0, None)
    if result:
        raise AssertionError(lib.lua_tolstring(state, -1, None).decode())


# Compile the complete addon; execute only the functions under test.
run(source, execute=False)
helpers = source.split('local function ItemID', 1)[1].split('local function key', 1)[0]
editor = source.split('local function AddItemToDropdown', 1)[1].split('-- Hidden fontstring', 1)[0]
buy_parser = source.split('local function ParseBuyInput', 1)[1].split('-- Static Popup Dialog', 1)[0]
merchant = source.split('function LazyWeirdo:MERCHANT_SHOW()', 1)[1].split('function LazyWeirdo:MERCHANT_CLOSED()', 1)[0]
handler = source.split('function LazyWeirdo:HandleItem', 1)[1].split('local authorized_loot', 1)[0]
# Handler section also includes START_LOOT_ROLL; end before the next helper.
handler = handler.split('-- Track', 1)[0] if '-- Track' in handler else handler
run('''
local cache = { [100] = "Pristine Black Diamond" }
function GetItemInfo(link) return cache[tonumber(string.match(link, "item:(%d+)"))] end
local function TitleCase(s) return s end
local function el_print(s) end
local ITEM_COLOR = ""
local NEED, GREED, PASS, OFF = 1, 2, 0, -1
local raid_config = {}
local function elem(t, v) for _, x in pairs(t) do if x == v then return true end end end
function GetRealZoneText() return "World" end
LazyWeirdo = {}
''' + 'local function ItemID' + helpers + 'local function AddItemToDropdown' + editor +
    'local function ParseBuyInput' + buy_parser +
    'function LazyWeirdo:MERCHANT_SHOW()' + merchant +
    'function LazyWeirdo:HandleItem' + handler.split('-- 0 pass', 1)[0] + '''
local list = {}
AddItemToDropdown(list, "100", "Need", true, true)
assert(list[1].id == 100 and list[1].name == "Pristine Black Diamond")
AddItemToDropdown(list, "item:100:0:0:0", "Need", true, true)
assert(#list == 1)
AddItemToDropdown(list, "99999", "Need", true, true)
assert(list[2].id == 99999 and ItemEntryName(list[2]) == "Item ID 99999")
AddItemToDropdown(list, "88888", "Need", true, true)
assert(#list == 3)
assert(whitelist_match(list, "unknown", 99999))
assert(not whitelist_match(list, "Pristine Black Diamond", 101))
assert(not whitelist_match(list, "Pristine Black Diamond", nil))
local legacy = { {name = "Pristine Black Diamond", enabled = true} }
assert(whitelist_match(legacy, "pristine black diamond"))
assert(not whitelist_match(legacy, "Black Diamond"))
assert(not whitelist_match(legacy, "Pristine Black Diamond Extra"))
assert(whitelist_match({"Pristine Black Diamond"}, "Pristine Black Diamond"))
legacy[1].enabled = false
assert(not whitelist_match(legacy, "Pristine Black Diamond"))
AddItemToDropdown(legacy, "100", "Need", true, true)
assert(#legacy == 1 and legacy[1].id == 100 and legacy[1].enabled == false)
local linked = {}
AddItemToDropdown(linked, "|cffffffff|Hitem:77777:0:0:0|h[Uncached Item]|h|r", "Pass", true, true)
assert(linked[1].id == 77777 and linked[1].name == "Uncached Item")
cache[99999] = "Now Cached"
assert(ItemEntryName(list[2]) == "Now Cached")
local same = {{id = 1, name = "Same"}, {id = 2, name = "Same"}}
RemoveItemFromDropdown(same, same[2], "Need")
assert(#same == 1 and same[1].id == 1)
assert(ItemID(" 100 ") == 100 and ItemID("item:100:0:0:0") == 100)
assert(not ItemID("0") and not ItemID("-1") and not ItemID("1.5"))
LazyWeirdoDB = {settings = {need_whitelist = true, greed_whitelist = true,
 pass_whitelist = true, general_boe_rule = OFF}, needlist = {{name="Pristine Black Diamond"}},
 greedlist = {}, passlist = {}}
assert(LazyWeirdo:HandleItem("Black Diamond", {}) == OFF)
assert(LazyWeirdo:HandleItem("Pristine Black Diamond", {}) == NEED)
LazyWeirdoDB.needlist = list
assert(LazyWeirdo:HandleItem("Different locale", {link="item:100:0:0:0"}) == NEED)
LazyWeirdoDB.needlist[1].enabled = false
LazyWeirdoDB.greedlist = {{id=100}}
assert(LazyWeirdo:HandleItem("Anything", {link="item:100:0:0:0"}) == GREED)
LazyWeirdoDB.settings.greed_whitelist = false
LazyWeirdoDB.passlist = {{id=100}}
local mode, matched = LazyWeirdo:HandleItem("Anything", {link="item:100:0:0:0"})
assert(mode == PASS and matched)
assert(LazyWeirdo:HandleItem("Anything", {bop=true}) == OFF)

format = string.format
LazyWeirdoDB.buylist = {}
ParseBuyInput(" 10x 100 ")
assert(LazyWeirdoDB.buylist[1].id == 100 and LazyWeirdoDB.buylist[1].count == 10)
ParseBuyInput("15 item:100:0:0:0")
assert(#LazyWeirdoDB.buylist == 1 and LazyWeirdoDB.buylist[1].count == 15)
ParseBuyInput("99999")
assert(LazyWeirdoDB.buylist[2].id == 99999 and LazyWeirdoDB.buylist[2].count == 20)
ParseBuyInput("8 |cffffffff|Hitem:77777:0:0:0|h[Unknown Item]|h|r")
assert(LazyWeirdoDB.buylist[3].id == 77777 and LazyWeirdoDB.buylist[3].count == 8)
ParseBuyInput("4 Name With Spaces")
assert(LazyWeirdoDB.buylist[4].name == "Name With Spaces")
local size = #LazyWeirdoDB.buylist
ParseBuyInput("0x 12345")
assert(#LazyWeirdoDB.buylist == size)
local sell = {}
AddItemToDropdown(sell, "12345", "Sell", true, true)
assert(sell[1].id == 12345 and not sell[1].name)
local function ItemLinkToName(link) return string.match(link, "%[(.-)%]") end
-- The real merchant function captures ItemLinkToName from the addon scope;
-- provide its equivalent globally here for the extracted function.
_G.ItemLinkToName = ItemLinkToName
function IsControlKeyDown() return false end
function GetContainerNumSlots(bag) return bag == 0 and 2 or 0 end
function GetContainerItemLink(bag, slot)
 return "|cffffffff|Hitem:" .. (slot == 1 and 100 or 101) .. ":0:0:0|h[Same Name]|h|r"
end
function GetContainerItemInfo(bag, slot) return nil, slot == 1 and 3 or 9 end
function GetMerchantNumItems() return 2 end
function GetMerchantItemInfo(i) return "Same Name", nil, nil, 1 end
function GetMerchantItemLink(i) return "item:" .. (i == 1 and 101 or 100) .. ":0:0:0" end
local purchased
function BuyMerchantItem(i, n) purchased = {i, n} end
function CreateFrame() return {SetScript = function(self, ev, callback) self.callback = callback end} end
function GetTime() return 10 end
function ClearCursor() end
local sold
function UseContainerItem(bag, slot) sold = {bag, slot} end
LazyWeirdoDB.settings = {auto_buy=true, auto_sell_list=true}
LazyWeirdoDB.buylist = {{id=100, count=10, enabled=true}}
LazyWeirdoDB.selllist = {{id=101, enabled=true}}
LazyWeirdo:MERCHANT_SHOW()
assert(purchased[1] == 2 and purchased[2] == 7)
assert(#LazyWeirdo.vendorSellFrame.queue == 1)
this = LazyWeirdo.vendorSellFrame
this.callback()
assert(sold[1] == 0 and sold[2] == 2)
purchased = nil
LazyWeirdoDB.buylist[1].enabled = false
LazyWeirdoDB.selllist[1].enabled = false
LazyWeirdo:MERCHANT_SHOW()
assert(not purchased)
-- Legacy names use literal full-name equality, including pattern characters.
assert(whitelist_match({{name="Thing (A)+"}}, "thing (a)+", 1))
assert(not whitelist_match({{name="Thing (A)+"}}, "Thing A", 1))

''')
lib.lua_close(state)
print('PASS: syntax, exact names, IDs/links, uncached items, duplicates, toggles, removal, rule priority, vendor ID selection and restock counts')
