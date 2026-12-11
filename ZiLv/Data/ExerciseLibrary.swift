import Foundation
import HealthKit

enum SpeedModel: String, Codable { case none, running, walking, cycling }

/// 训练部位（动作库的一级分类）
enum BodyPart: String, Codable, CaseIterable, Identifiable {
    case chest, back, shoulders, legs, glutes, arms, core, fullBody, cardio, sports, flexibility, daily
    var id: String { rawValue }
    var title: String {
        switch self {
        case .chest: return "胸"
        case .back: return "背"
        case .shoulders: return "肩"
        case .legs: return "腿"
        case .glutes: return "臀"
        case .arms: return "手臂"
        case .core: return "核心"
        case .fullBody: return "全身"
        case .cardio: return "有氧"
        case .sports: return "球类"
        case .flexibility: return "拉伸/身心"
        case .daily: return "日常"
        }
    }
    var isStrength: Bool { [.chest, .back, .shoulders, .legs, .glutes, .arms, .core, .fullBody].contains(self) }
}

enum Equipment: String, Codable, CaseIterable, Identifiable {
    case barbell, dumbbell, machine, cable, smith, kettlebell, bodyweight, band, none
    var id: String { rawValue }
    var title: String {
        switch self {
        case .barbell: return "杠铃"
        case .dumbbell: return "哑铃"
        case .machine: return "器械"
        case .cable: return "绳索"
        case .smith: return "史密斯"
        case .kettlebell: return "壶铃"
        case .bodyweight: return "自重"
        case .band: return "弹力带"
        case .none: return "无"
        }
    }
}

/// 每组记录什么
enum RecordType: String, Codable, CaseIterable, Identifiable {
    case weightReps, reps, time, distanceTime
    var id: String { rawValue }
    var title: String {
        switch self {
        case .weightReps: return "重量 × 次数"
        case .reps: return "次数（自重）"
        case .time: return "时长"
        case .distanceTime: return "距离 + 时长"
        }
    }
}

struct Exercise: Identifiable, Hashable {
    var id: String { name }
    let name: String
    let category: ExerciseCategory
    /// 代谢当量，取自 2011/2024 Compendium of Physical Activities
    let met: Double
    let healthType: HKWorkoutActivityType
    var usesDistance: Bool = false
    var speedModel: SpeedModel = .none
    var bodyPart: BodyPart = .fullBody
    var equipment: Equipment = .none
    var recordType: RecordType = .time
    /// 内置动作的目标肌群（第一个为主要肌群）
    var builtinMuscles: [Muscle] = []
    /// 自定义动作附带的信息（内置动作为 nil，指导内容见 ExerciseGuides）
    var custom: CustomExercise? = nil

    var isStrength: Bool { category == .strength }
    var isCustom: Bool { custom != nil }

    var muscles: [Muscle] {
        if let custom { return custom.muscles }
        if !builtinMuscles.isEmpty { return builtinMuscles }
        return MuscleMap.muscles(forExercise: name)
    }

    static func == (l: Exercise, r: Exercise) -> Bool { l.name == r.name && l.isCustom == r.isCustom }
    func hash(into h: inout Hasher) { h.combine(name); h.combine(isCustom) }
}

// MARK: - 构造辅助

/// 力量动作
private func S(_ name: String, _ part: BodyPart, _ eq: Equipment, _ met: Double, _ muscles: [Muscle],
               _ record: RecordType? = nil, hk: HKWorkoutActivityType = .traditionalStrengthTraining) -> Exercise {
    let r = record ?? (eq == .bodyweight ? .reps : .weightReps)
    return Exercise(name: name, category: .strength, met: met, healthType: eq == .bodyweight ? .functionalStrengthTraining : hk,
                    bodyPart: part, equipment: eq, recordType: r, builtinMuscles: muscles)
}

/// 有氧/球类/柔韧/日常
private func C(_ name: String, _ cat: ExerciseCategory, _ met: Double, _ hk: HKWorkoutActivityType,
               distance: Bool = false, speed: SpeedModel = .none) -> Exercise {
    let part: BodyPart = [.cardio: .cardio, .ball: .sports, .flexibility: .flexibility, .daily: .daily][cat] ?? .cardio
    return Exercise(name: name, category: cat, met: met, healthType: hk, usesDistance: distance, speedModel: speed,
                    bodyPart: part, equipment: .none, recordType: distance ? .distanceTime : .time)
}

enum ExerciseLibrary {
    static let all: [Exercise] = [
        // 有氧
        C("跑步", .cardio, 9.8, .running, distance: true, speed: .running),
        C("慢跑", .cardio, 7.0, .running, distance: true, speed: .running),
        C("跑步机", .cardio, 8.3, .running, distance: true, speed: .running),
        C("跑步机爬坡走", .cardio, 6.0, .walking),
        C("快走", .cardio, 4.3, .walking, distance: true, speed: .walking),
        C("散步", .cardio, 3.0, .walking, distance: true, speed: .walking),
        C("徒步登山", .cardio, 6.0, .hiking, distance: true),
        C("骑行（户外）", .cardio, 7.5, .cycling, distance: true, speed: .cycling),
        C("动感单车", .cardio, 8.5, .cycling),
        C("椭圆机", .cardio, 5.0, .elliptical),
        C("划船机", .cardio, 7.0, .rowing, distance: true),
        C("爬楼梯 / 楼梯机", .cardio, 9.0, .stairClimbing),
        C("跳绳", .cardio, 11.0, .jumpRope),
        C("游泳（自由泳）", .cardio, 8.3, .swimming, distance: true),
        C("游泳（蛙泳）", .cardio, 5.3, .swimming, distance: true),
        C("HIIT", .cardio, 8.0, .highIntensityIntervalTraining),
        C("有氧操 / 跳操", .cardio, 7.3, .cardioDance),
        C("开合跳", .cardio, 8.0, .highIntensityIntervalTraining),
        C("波比跳", .cardio, 8.0, .highIntensityIntervalTraining),
        C("登山跑", .cardio, 8.0, .highIntensityIntervalTraining),
        C("跳舞", .cardio, 5.5, .socialDance),

        // 胸
        S("卧推", .chest, .barbell, 5.0, [.chest, .triceps, .shoulders]),
        S("上斜卧推", .chest, .barbell, 5.0, [.chest, .shoulders, .triceps]),
        S("下斜卧推", .chest, .barbell, 5.0, [.chest, .triceps]),
        S("史密斯卧推", .chest, .smith, 5.0, [.chest, .triceps, .shoulders]),
        S("哑铃卧推", .chest, .dumbbell, 5.0, [.chest, .triceps, .shoulders]),
        S("上斜哑铃卧推", .chest, .dumbbell, 5.0, [.chest, .shoulders, .triceps]),
        S("器械推胸", .chest, .machine, 4.5, [.chest, .triceps]),
        S("飞鸟", .chest, .dumbbell, 3.5, [.chest, .shoulders]),
        S("蝴蝶机夹胸", .chest, .machine, 3.5, [.chest]),
        S("绳索夹胸", .chest, .cable, 3.5, [.chest, .shoulders]),
        S("俯卧撑", .chest, .bodyweight, 3.8, [.chest, .triceps, .shoulders, .abs]),
        S("上斜俯卧撑", .chest, .bodyweight, 3.5, [.chest, .triceps]),
        S("钻石俯卧撑", .chest, .bodyweight, 4.0, [.triceps, .chest]),
        S("双杠臂屈伸", .chest, .bodyweight, 6.0, [.chest, .triceps, .shoulders]),

        // 背
        S("硬拉", .back, .barbell, 6.0, [.hamstrings, .glutes, .lowerBack, .traps, .forearms, .quads]),
        S("引体向上", .back, .bodyweight, 8.0, [.lats, .biceps, .forearms]),
        S("辅助引体向上", .back, .machine, 5.0, [.lats, .biceps]),
        S("高位下拉", .back, .cable, 5.0, [.lats, .biceps]),
        S("反握高位下拉", .back, .cable, 5.0, [.lats, .biceps]),
        S("坐姿划船", .back, .cable, 5.0, [.lats, .traps, .biceps]),
        S("杠铃划船", .back, .barbell, 6.0, [.lats, .traps, .biceps, .lowerBack]),
        S("T杠划船", .back, .barbell, 6.0, [.lats, .traps, .biceps]),
        S("哑铃划船", .back, .dumbbell, 5.0, [.lats, .traps, .biceps]),
        S("器械划船", .back, .machine, 4.5, [.lats, .traps, .biceps]),
        S("直臂下压", .back, .cable, 3.5, [.lats]),
        S("反向划船", .back, .bodyweight, 4.5, [.lats, .traps, .biceps]),
        S("山羊挺身", .back, .bodyweight, 3.5, [.lowerBack, .glutes, .hamstrings]),
        S("杠铃耸肩", .back, .barbell, 3.5, [.traps, .forearms]),
        S("哑铃耸肩", .back, .dumbbell, 3.5, [.traps, .forearms]),

        // 肩
        S("推举", .shoulders, .barbell, 5.0, [.shoulders, .triceps, .traps]),
        S("哑铃推举", .shoulders, .dumbbell, 5.0, [.shoulders, .triceps]),
        S("阿诺德推举", .shoulders, .dumbbell, 5.0, [.shoulders, .triceps]),
        S("器械推肩", .shoulders, .machine, 4.5, [.shoulders, .triceps]),
        S("史密斯推肩", .shoulders, .smith, 5.0, [.shoulders, .triceps]),
        S("侧平举", .shoulders, .dumbbell, 3.5, [.shoulders]),
        S("绳索侧平举", .shoulders, .cable, 3.5, [.shoulders]),
        S("前平举", .shoulders, .dumbbell, 3.5, [.shoulders]),
        S("俯身飞鸟", .shoulders, .dumbbell, 3.5, [.shoulders, .traps]),
        S("器械反向飞鸟", .shoulders, .machine, 3.5, [.shoulders, .traps]),
        S("面拉", .shoulders, .cable, 3.5, [.shoulders, .traps]),
        S("直立划船", .shoulders, .barbell, 4.0, [.shoulders, .traps]),

        // 腿
        S("深蹲", .legs, .barbell, 5.0, [.quads, .glutes, .hamstrings]),
        S("前蹲", .legs, .barbell, 5.5, [.quads, .glutes, .abs]),
        S("高脚杯深蹲", .legs, .dumbbell, 5.0, [.quads, .glutes]),
        S("史密斯深蹲", .legs, .smith, 5.0, [.quads, .glutes]),
        S("哈克深蹲", .legs, .machine, 5.0, [.quads, .glutes]),
        S("腿举", .legs, .machine, 5.0, [.quads, .glutes]),
        S("腿屈伸", .legs, .machine, 3.5, [.quads]),
        S("坐姿腿弯举", .legs, .machine, 3.5, [.hamstrings]),
        S("俯卧腿弯举", .legs, .machine, 3.5, [.hamstrings]),
        S("弓步蹲", .legs, .dumbbell, 4.0, [.quads, .glutes, .hamstrings]),
        S("箭步走", .legs, .dumbbell, 5.0, [.quads, .glutes, .hamstrings]),
        S("保加利亚分腿蹲", .legs, .dumbbell, 5.0, [.quads, .glutes, .hamstrings]),
        S("罗马尼亚硬拉", .legs, .barbell, 5.0, [.hamstrings, .glutes, .lowerBack]),
        S("早安式", .legs, .barbell, 4.5, [.hamstrings, .lowerBack, .glutes]),
        S("提踵", .legs, .machine, 3.0, [.calves]),
        S("坐姿提踵", .legs, .machine, 3.0, [.calves]),
        S("深蹲跳", .legs, .bodyweight, 8.0, [.quads, .glutes, .calves]),
        S("跳箱", .legs, .bodyweight, 8.0, [.quads, .glutes, .calves]),

        // 臀
        S("臀桥", .glutes, .bodyweight, 3.5, [.glutes, .hamstrings]),
        S("单腿臀桥", .glutes, .bodyweight, 3.5, [.glutes, .hamstrings]),
        S("杠铃臀推", .glutes, .barbell, 5.0, [.glutes, .hamstrings]),
        S("器械臀推", .glutes, .machine, 4.5, [.glutes, .hamstrings]),
        S("相扑硬拉", .glutes, .barbell, 6.0, [.glutes, .quads, .hamstrings, .lowerBack]),
        S("相扑深蹲", .glutes, .dumbbell, 5.0, [.glutes, .quads]),
        S("绳索后踢腿", .glutes, .cable, 3.5, [.glutes]),
        S("髋外展机", .glutes, .machine, 3.0, [.glutes]),
        S("髋内收机", .glutes, .machine, 3.0, [.quads]),
        S("蚌式开合", .glutes, .band, 2.8, [.glutes], .reps),
        S("驴踢腿", .glutes, .bodyweight, 3.0, [.glutes, .hamstrings]),

        // 手臂
        S("二头弯举", .arms, .dumbbell, 3.5, [.biceps, .forearms]),
        S("杠铃弯举", .arms, .barbell, 3.5, [.biceps, .forearms]),
        S("锤式弯举", .arms, .dumbbell, 3.5, [.biceps, .forearms]),
        S("牧师凳弯举", .arms, .barbell, 3.5, [.biceps]),
        S("绳索弯举", .arms, .cable, 3.5, [.biceps]),
        S("集中弯举", .arms, .dumbbell, 3.0, [.biceps]),
        S("三头臂屈伸", .arms, .dumbbell, 3.5, [.triceps]),
        S("绳索下压", .arms, .cable, 3.5, [.triceps]),
        S("仰卧臂屈伸", .arms, .barbell, 3.5, [.triceps]),
        S("窄距卧推", .arms, .barbell, 5.0, [.triceps, .chest]),
        S("腕弯举", .arms, .dumbbell, 2.5, [.forearms]),

        // 核心
        S("平板支撑", .core, .bodyweight, 3.8, [.abs, .obliques, .shoulders], .time),
        S("侧平板支撑", .core, .bodyweight, 3.8, [.obliques, .abs], .time),
        S("卷腹", .core, .bodyweight, 3.8, [.abs]),
        S("绳索卷腹", .core, .cable, 3.8, [.abs]),
        S("俄罗斯转体", .core, .bodyweight, 3.8, [.obliques, .abs]),
        S("悬垂举腿", .core, .bodyweight, 4.5, [.abs, .obliques, .forearms]),
        S("仰卧举腿", .core, .bodyweight, 3.8, [.abs]),
        S("健腹轮", .core, .bodyweight, 4.5, [.abs, .lats, .shoulders]),
        S("死虫", .core, .bodyweight, 3.0, [.abs]),
        S("鸟狗式", .core, .bodyweight, 3.0, [.lowerBack, .abs, .glutes]),

        // 全身
        S("力量训练（综合）", .fullBody, .none, 5.0, [], .time),
        S("壶铃摇摆", .fullBody, .kettlebell, 9.8, [.glutes, .hamstrings, .lowerBack, .shoulders]),
        S("土耳其起立", .fullBody, .kettlebell, 6.0, [.shoulders, .abs, .glutes]),
        S("高翻", .fullBody, .barbell, 6.0, [.hamstrings, .glutes, .traps, .quads, .shoulders]),
        S("抓举", .fullBody, .barbell, 6.0, [.shoulders, .traps, .glutes, .quads, .hamstrings]),
        S("挺举", .fullBody, .barbell, 6.0, [.quads, .glutes, .shoulders, .triceps, .traps]),
        S("农夫行走", .fullBody, .dumbbell, 6.0, [.forearms, .traps, .abs], .time),
        S("战绳", .fullBody, .none, 8.0, [.shoulders, .forearms, .abs], .time),
        S("药球砸地", .fullBody, .none, 7.0, [.lats, .abs, .shoulders], .reps),

        // 球类
        C("篮球", .ball, 6.5, .basketball),
        C("足球", .ball, 7.0, .soccer),
        C("羽毛球", .ball, 5.5, .badminton),
        C("乒乓球", .ball, 4.0, .tableTennis),
        C("网球", .ball, 7.3, .tennis),
        C("排球", .ball, 4.0, .volleyball),
        C("匹克球", .ball, 4.5, .pickleball),

        // 柔韧 / 身心
        C("瑜伽", .flexibility, 2.8, .yoga),
        C("流瑜伽", .flexibility, 4.0, .yoga),
        C("普拉提", .flexibility, 3.0, .pilates),
        C("拉伸", .flexibility, 2.3, .flexibility),
        C("泡沫轴放松", .flexibility, 2.0, .flexibility),
        C("太极拳", .flexibility, 3.0, .taiChi),
        C("拳击 / 搏击", .flexibility, 7.8, .boxing),

        // 日常
        C("家务", .daily, 3.3, .other),
        C("通勤骑车", .daily, 6.8, .cycling, distance: true, speed: .cycling),
        C("带娃 / 遛狗", .daily, 3.0, .walking),
        C("园艺", .daily, 3.8, .other)
    ]

    private static let index: [String: Exercise] = Dictionary(all.map { ($0.name, $0) }, uniquingKeysWith: { a, _ in a })

    static func named(_ name: String) -> Exercise? { index[name] }

    static func byCategory(_ c: ExerciseCategory) -> [Exercise] { all.filter { $0.category == c } }
    static func byPart(_ p: BodyPart) -> [Exercise] { all.filter { $0.bodyPart == p } }

    /// 从"健康"导入的体能训练类型 → 本地名称与 MET
    static func fromHealth(_ type: HKWorkoutActivityType) -> Exercise {
        if type == .traditionalStrengthTraining || type == .functionalStrengthTraining {
            return named("力量训练（综合）")!
        }
        if type != .other, let match = all.first(where: { $0.healthType == type }) { return match }
        return Exercise(name: "其他运动", category: .cardio, met: 4.0, healthType: type)
    }
}
