import Foundation

/// 餐廳類別：依店名與筆記的關鍵字猜測，使用者可再手動修改。
public enum Category {
    public static let uncategorized = "未分類"

    /// 依比對優先順序排列（例如「麵包」要先被歸到烘焙，才不會被當成麵食）。
    static let rules: [(String, [String])] = [
        ("火鍋", ["火鍋", "鍋物", "涮涮", "麻辣鍋", "壽喜燒", "薑母鴨", "羊肉爐", "酸菜白肉", "shabu"]),
        ("早餐／包點／麵點", ["早餐", "早午餐", "brunch", "包子", "饅頭", "蛋餅", "豆漿", "燒餅", "煎包", "小籠"]),
        ("咖啡／甜點／烘焙", ["咖啡", "café", "cafe", "coffee", "甜點", "烘焙", "麵包", "蛋糕", "bakery", "dessert", "豆花", "冰品", "剉冰", "布丁", "可麗露", "茶館"]),
        ("酒吧／餐酒館", ["酒吧", "bar", "餐酒館", "bistro", "pub", "啤酒", "酒館", "taproom"]),
        ("日式", ["壽司", "拉麵", "丼", "日式", "燒肉", "居酒屋", "定食", "鰻", "天婦羅", "烏龍", "串燒", "豬排", "ramen", "sushi", "yakiniku", "和食", "割烹"]),
        ("港式", ["港式", "茶餐廳", "點心", "燒臘", "飲茶", "腸粉"]),
        ("西北／羊肉", ["羊肉", "新疆", "西北", "蘭州", "肉夾饃", "陝西"]),
        ("義式／西式", ["義式", "義大利", "pasta", "披薩", "pizza", "牛排", "法式", "西班牙", "steak", "trattoria", "osteria", "西餐"]),
        ("美式／漢堡／BBQ", ["漢堡", "burger", "bbq", "美式", "炸雞", "肋排", "烤肉"]),
        ("異國料理", ["泰式", "泰國", "越南", "韓式", "韓國", "印度", "墨西哥", "南洋", "星馬", "緬甸", "thai", "korean", "pho", "咖哩", "中東"]),
        ("蔬食", ["蔬食", "素食", "vegan", "vegetarian"]),
        ("麵食", ["牛肉麵", "麵", "餛飩", "水餃", "抄手", "米粉", "粄條"]),
        ("小吃／飯食", ["小吃", "便當", "滷肉飯", "魯肉飯", "雞肉飯", "肉圓", "臭豆腐", "鹽酥雞", "飯", "粥", "米糕", "碗粿"]),
        ("中式餐廳／熱炒", ["熱炒", "川菜", "湘菜", "台菜", "合菜", "江浙", "客家", "海鮮", "烤鴨", "中式", "小館", "餐廳"]),
    ]

    public static let all: [String] = rules.map(\.0) + [uncategorized]

    public static func guess(name: String, note: String = "") -> String {
        let text = (name + " " + note).lowercased()
        for (category, keywords) in rules where keywords.contains(where: { text.contains($0.lowercased()) }) {
            return category
        }
        return uncategorized
    }
}
