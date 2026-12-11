import SwiftUI
import SwiftData

struct TodayView: View {
    @Bindable var profile: UserProfile
    @Environment(HealthKitManager.self) private var health
    @Query(sort: \FoodEntry.date) private var foods: [FoodEntry]
    @Query(sort: \WorkoutRecord.date) private var workouts: [WorkoutRecord]
    @Query(filter: #Predicate<WorkoutPlan> { $0.isActive }, sort: \WorkoutPlan.createdAt, order: .reverse)
    private var plans: [WorkoutPlan]
    @State private var date = Date.now
    @State private var showProfile = false
    /// 首页圆环是否把运动消耗加回饮食预算（记住用户选择）
    @AppStorage("ring_counts_exercise") private var countsExercise = true

    private var dayFoods: [FoodEntry] { foods.filter { Calendar.current.isDate($0.date, inSameDayAs: date) } }
    private var dayWorkouts: [WorkoutRecord] { workouts.filter { Calendar.current.isDate($0.date, inSameDayAs: date) } }

    var body: some View {
        let targets = CalorieCalculator.targets(for: profile)
        let intake = dayFoods.reduce(Nutrition()) {
            $0 + Nutrition(calories: $1.calories, protein: $1.protein, carbs: $1.carbs, fat: $1.fat)
        }
        let burned = dayWorkouts.reduce(0) { $0 + $1.calories }
        let budget = targets.calories + (countsExercise ? burned : 0)
        let remaining = budget - intake.calories

        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    DaySwitcher(date: $date)

                    Card {
                        Picker("预算方式", selection: $countsExercise) {
                            Text("计入运动").tag(true)
                            Text("不计运动").tag(false)
                        }
                        .pickerStyle(.segmented)
                        HStack(spacing: 20) {
                            ZStack {
                                BudgetRing(target: targets.calories, exercise: countsExercise ? burned : 0, intake: intake.calories)
                                VStack(spacing: 2) {
                                    Text(remaining >= 0 ? "还可以吃" : "已超出").font(.caption).foregroundStyle(.secondary)
                                    Text("\(Int(abs(remaining)))").font(.title.bold().monospacedDigit())
                                        .foregroundStyle(remaining >= 0 ? Color.primary : BudgetRing.overColor)
                                    Text("千卡").font(.caption2).foregroundStyle(.secondary)
                                }
                            }
                            .frame(width: 140, height: 140)

                            VStack(alignment: .leading, spacing: 10) {
                                stat("饮食目标", targets.calories, "target", .secondary)
                                stat("已摄入", intake.calories, "fork.knife", .brand)
                                stat(countsExercise ? "运动消耗" : "运动消耗（未计入）", burned, "flame", BudgetRing.exerciseColor)
                            }
                        }
                        Text(countsExercise
                             ? "预算 = 饮食目标 + 运动消耗，运动多消耗的可以多吃。"
                             : "预算只按饮食目标，运动消耗不加回来，直接变成额外的热量缺口。")
                            .font(.caption2).foregroundStyle(.secondary)
                        Divider()
                        HStack(spacing: 12) {
                            MacroBar(title: "蛋白质", value: intake.protein, target: targets.protein, color: .proteinColor)
                            MacroBar(title: "碳水", value: intake.carbs, target: targets.carbs, color: .carbsColor)
                            MacroBar(title: "脂肪", value: intake.fat, target: targets.fat, color: .fatColor)
                        }
                    }

                    if Calendar.current.isDateInToday(date), health.isAvailable {
                        Card {
                            Label("来自\"健康\"", systemImage: "heart.fill").font(.headline).foregroundStyle(.pink)
                            HStack {
                                VStack(alignment: .leading) {
                                    Text("\(Int(health.steps))").font(.title2.bold().monospacedDigit())
                                    Text("步数").font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                VStack(alignment: .leading) {
                                    Text("\(Int(health.activeEnergy))").font(.title2.bold().monospacedDigit())
                                    Text("活动能量（千卡）").font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                            }
                            Text("活动能量包含本 App 写入的运动及 Apple Watch 等设备记录，仅供参考，不计入上方预算以免重复。")
                                .font(.caption2).foregroundStyle(.secondary)
                        }
                    }

                    if profile.sex == .female {
                        NavigationLink { CycleHomeView() } label: {
                            Card {
                                HStack {
                                    Label("经期", systemImage: "drop.fill").font(.headline).foregroundStyle(.pink)
                                    Spacer()
                                    CyclePhaseBadge(date: date)
                                    Image(systemName: "chevron.right").foregroundStyle(.tertiary)
                                }
                            }
                        }
                        .buttonStyle(.plain)
                    }

                    if let plan = plans.first, let day = plan.day(for: date) {
                        NavigationLink {
                            PlanDayDetailView(plan: plan, day: day, date: date, profile: profile)
                        } label: {
                            Card {
                                HStack {
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(Calendar.current.isDateInToday(date) ? "今日训练" : "当日训练")
                                            .font(.caption).foregroundStyle(.secondary)
                                        Text(day.title).font(.headline)
                                        Text(day.isRest ? day.focus : "\(day.exercises.count) 个动作 · 约 \(Int(PlanGenerator.estimatedCalories(for: day, body: profile.body))) 千卡")
                                            .font(.caption).foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    if plan.isCompleted(date) {
                                        Image(systemName: "checkmark.seal.fill").font(.title).foregroundStyle(Color.brand)
                                    } else {
                                        Image(systemName: "chevron.right").foregroundStyle(.tertiary)
                                    }
                                }
                            }
                        }
                        .buttonStyle(.plain)
                    }

                    Card {
                        Text("饮食").font(.headline)
                        ForEach(MealType.allCases) { meal in
                            let items = dayFoods.filter { $0.meal == meal }
                            HStack {
                                Label(meal.title, systemImage: meal.symbol)
                                Spacer()
                                Text(items.isEmpty ? "未记录" : "\(Int(items.reduce(0) { $0 + $1.calories })) 千卡")
                                    .foregroundStyle(items.isEmpty ? .tertiary : .secondary)
                            }
                            .font(.subheadline)
                        }
                    }

                    if !dayWorkouts.isEmpty {
                        Card {
                            Text("运动").font(.headline)
                            ForEach(dayWorkouts) { w in
                                HStack {
                                    Text(w.exerciseName)
                                    Spacer()
                                    Text("\(Int(w.durationMinutes)) 分钟 · \(Int(w.calories)) 千卡").foregroundStyle(.secondary)
                                }
                                .font(.subheadline)
                            }
                        }
                    }
                }
                .padding(.horizontal)
                .padding(.bottom)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("你好，\(profile.name)")
            .toolbarTitleDisplayMode(.inlineLarge)
            .refreshable { await health.refreshToday() }
            .toolbar {
                Button { showProfile = true } label: { Image(systemName: "person.crop.circle").font(.title3) }
            }
            .sheet(isPresented: $showProfile) { ProfileView(profile: profile) }
        }
    }

    private func stat(_ title: String, _ value: Double, _ icon: String, _ color: Color) -> some View {
        HStack {
            Image(systemName: icon).frame(width: 20).foregroundStyle(color)
            VStack(alignment: .leading, spacing: 0) {
                Text(title).font(.caption).foregroundStyle(.secondary)
                Text("\(Int(value)) 千卡").font(.subheadline.monospacedDigit())
            }
        }
    }
}
