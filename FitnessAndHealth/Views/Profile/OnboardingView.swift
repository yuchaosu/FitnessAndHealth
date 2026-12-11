import SwiftUI
import SwiftData

struct OnboardingView: View {
    @Environment(\.modelContext) private var context
    @Environment(HealthKitManager.self) private var health
    @State private var draft = ProfileDraft()

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("欢迎使用轻记健康").font(.title2.bold())
                        Text("填写基础信息，用于计算基础代谢、运动消耗和每日饮食目标。所有数据仅保存在本机。")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
                    Button {
                        Task {
                            await health.requestAuthorization()
                            if let h = await health.latestHeightCm() { draft.heightCm = h.rounded() }
                            if let w = await health.latestWeightKg() { draft.weightKg = (w * 10).rounded() / 10 }
                        }
                    } label: {
                        Label("从\"健康\"读取身高体重", systemImage: "heart.text.square")
                    }
                }
                ProfileFormSections(draft: $draft)
            }
            .navigationTitle("开始")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") {
                        let p = UserProfile()
                        draft.apply(to: p)
                        context.insert(p)
                        context.insert(WeightRecord(weightKg: p.weightKg))
                    }
                }
            }
        }
    }
}

/// 表单编辑用的值类型副本，避免编辑过程中频繁写库
struct ProfileDraft {
    var name = "我"
    var sex: Sex = .male
    var birthDate = Calendar.current.date(byAdding: .year, value: -28, to: .now)!
    var heightCm: Double = 170
    var weightKg: Double = 65
    var targetWeightKg: Double = 62
    var goal: FitnessGoal = .loseFat
    var activity: ActivityLevel = .sedentary
    var experience: ExperienceLevel = .beginner
    var trainingDays = 3
    var minutes = 45
    var hasGym = true
    var customCalories: Double = 0

    init() {}
    init(_ p: UserProfile) {
        name = p.name; sex = p.sex; birthDate = p.birthDate; heightCm = p.heightCm; weightKg = p.weightKg
        targetWeightKg = p.targetWeightKg; goal = p.goal; activity = p.activity; experience = p.experience
        trainingDays = p.trainingDaysPerWeek; minutes = p.minutesPerSession; hasGym = p.hasGymAccess
        customCalories = p.customCalorieTarget
    }

    func apply(to p: UserProfile) {
        p.name = name; p.sex = sex; p.birthDate = birthDate; p.heightCm = heightCm; p.weightKg = weightKg
        p.targetWeightKg = targetWeightKg; p.goal = goal; p.activity = activity; p.experience = experience
        p.trainingDaysPerWeek = trainingDays; p.minutesPerSession = minutes; p.hasGymAccess = hasGym
        p.customCalorieTarget = customCalories
    }
}

struct ProfileFormSections: View {
    @Binding var draft: ProfileDraft

    var body: some View {
        Section("身体数据") {
            TextField("昵称", text: $draft.name)
            Picker("性别", selection: $draft.sex) {
                ForEach(Sex.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            DatePicker("出生日期", selection: $draft.birthDate, in: ...Date.now, displayedComponents: .date)
            Stepper(value: $draft.heightCm, in: 120...220, step: 1) {
                LabeledContent("身高", value: "\(Int(draft.heightCm)) cm")
            }
            Stepper(value: $draft.weightKg, in: 30...200, step: 0.5) {
                LabeledContent("体重", value: "\(draft.weightKg.cleanString) kg")
            }
            Stepper(value: $draft.targetWeightKg, in: 30...200, step: 0.5) {
                LabeledContent("目标体重", value: "\(draft.targetWeightKg.cleanString) kg")
            }
        }
        Section("目标与习惯") {
            Picker("健身目的", selection: $draft.goal) {
                ForEach(FitnessGoal.allCases) { Label($0.title, systemImage: $0.symbol).tag($0) }
            }
            Picker("日常活动量", selection: $draft.activity) {
                ForEach(ActivityLevel.allCases) { Text($0.title).tag($0) }
            }
            Picker("训练经验", selection: $draft.experience) {
                ForEach(ExperienceLevel.allCases) { Text($0.title).tag($0) }
            }
            Stepper("每周训练 \(draft.trainingDays) 天", value: $draft.trainingDays, in: 2...6)
            Stepper("每次 \(draft.minutes) 分钟", value: $draft.minutes, in: 20...120, step: 5)
            Toggle("可以去健身房", isOn: $draft.hasGym)
        }
    }
}
