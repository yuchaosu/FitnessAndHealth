import XCTest
@testable import ZiLv

/// 关键词提取：Vision 识别对了、但排版不是"一行一个营养素"时也要能取到数
final class NutrientKeywordTests: XCTestCase {
    /// 文字式：一句话里有多个营养素
    func testInlineTextChina() {
        let r = NutritionLabelParser.parse(lines: ["营养成分表(每100g)：能量1500kJ，蛋白质10.0g，脂肪5.0g，碳水化合物60.0g，钠300mg"])
        XCTAssertEqual(r.per100.kcal, 1500 / 4.184, accuracy: 0.5)
        XCTAssertEqual(r.per100.protein, 10)
        XCTAssertEqual(r.per100.fat, 5)
        XCTAssertEqual(r.per100.carbs, 60)
        XCTAssertEqual(r.sodiumMg, 300)
        XCTAssertEqual(r.energyKJ, 1500)
    }

    /// 两列并排的表格被识别成一行
    func testTwoNutrientsPerLine() {
        let r = NutritionLabelParser.parse(lines: ["营养成分表", "项目 每100克 NRV%",
                                                   "能量 2100千焦 25% 蛋白质 8.0克 13%",
                                                   "脂肪 30.0克 50% 碳水化合物 52.0克 17%", "钠 500毫克 25%"])
        XCTAssertEqual(r.per100.protein, 8)
        XCTAssertEqual(r.per100.fat, 30)
        XCTAssertEqual(r.per100.carbs, 52)
        XCTAssertEqual(r.sodiumMg, 500)
    }

    /// 按列读出：先是一列名称，再是一列数值，再是一列 NRV%
    func testColumnOrderOCR() {
        let r = NutritionLabelParser.parse(lines: ["营养成分表", "项目", "能量", "蛋白质", "脂肪", "碳水化合物", "钠",
                                                   "每100克", "1520千焦", "6.5克", "20.1克", "55.0克", "400毫克",
                                                   "NRV%", "18%", "11%", "34%", "18%", "20%"])
        XCTAssertEqual(r.per100.kcal, 1520 / 4.184, accuracy: 0.5)
        XCTAssertEqual(r.per100.protein, 6.5)
        XCTAssertEqual(r.per100.fat, 20.1)
        XCTAssertEqual(r.per100.carbs, 55)
        XCTAssertEqual(r.sodiumMg, 400)
    }

    /// 名称和数值被拆成上下两行
    func testValueOnNextLine() {
        let r = NutritionLabelParser.parse(lines: ["营养成分表 每100g", "蛋白质", "12.0g", "脂肪", "3.5g", "钠", "0.2g"])
        XCTAssertEqual(r.per100.protein, 12)
        XCTAssertEqual(r.per100.fat, 3.5)
        XCTAssertEqual(r.sodiumMg ?? 0, 200, accuracy: 0.001)
    }

    /// 饱和脂肪、添加糖不能被当成脂肪、糖；kJ 与 kcal 并列
    func testSubNutrientsAndDualEnergy() {
        let r = NutritionLabelParser.parse(lines: ["营养成分表 每100克", "能量 1500kJ(359kcal)", "脂肪 12g 饱和脂肪 4g 反式脂肪 0g",
                                                   "碳水化合物 50g 糖 20g 添加糖 15g", "膳食纤维 3g", "蛋白质 10g", "钠 120mg"])
        XCTAssertEqual(r.per100.kcal, 359)
        XCTAssertEqual(r.energyKJ, 1500)
        XCTAssertEqual(r.per100.fat, 12)
        XCTAssertEqual(r.saturatedFat, 4)
        XCTAssertEqual(r.transFat, 0)
        XCTAssertEqual(r.sugar, 20)
        XCTAssertEqual(r.addedSugar, 15)
        XCTAssertEqual(r.fiber, 3)
    }

    /// 美国标签文字式（一段话）
    func testUSInline() {
        let r = NutritionLabelParser.parse(lines: ["Nutrition Facts Serving size 1 bar (40g) Calories 190 Total Fat 7g Saturated Fat 2g Sodium 150mg Total Carbohydrate 25g Dietary Fiber 3g Total Sugars 10g Includes 8g Added Sugars Protein 9g"])
        XCTAssertEqual(r.servingGrams, 40)
        XCTAssertTrue(r.isPerServing)
        XCTAssertEqual(r.printed(r.per100.kcal), 190, accuracy: 0.01)
        XCTAssertEqual(r.printed(r.per100.fat), 7, accuracy: 0.01)
        XCTAssertEqual(r.printed(r.saturatedFat ?? 0), 2, accuracy: 0.01)
        XCTAssertEqual(r.printed(r.sodiumMg ?? 0), 150, accuracy: 0.01)
        XCTAssertEqual(r.printed(r.sugar ?? 0), 10, accuracy: 0.01)
        XCTAssertEqual(r.printed(r.addedSugar ?? 0), 8, accuracy: 0.01)
        XCTAssertEqual(r.printed(r.per100.protein), 9, accuracy: 0.01)
    }
}
