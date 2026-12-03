import Foundation

/// 内置 11 套专业模板：6 套泳池游泳 + 5 套力量/HIIT/核心健身
enum SwimTemplates {
    static let swimTemplates: [SwimPlan] = [
        aerobicEndurance1000,
        freestyleInterval1500,
        breaststrokeTechnique1200,
        medleyRhythm1600,
        lunchQuickBurn800,
        drillEfficiency1000
    ]

    static let fitnessTemplates: [SwimPlan] = [
        pushDayChestShoulders,
        pullDayBackBiceps,
        legDaySwimPower,
        hiitFullBody20Min,
        swimmerCoreStability15Min
    ]

    static let all: [SwimPlan] = swimTemplates + fitnessTemplates

    // MARK: - 泳池游泳模板（6 套）

    /// 1. 自由泳有氧耐力 1000m（适合日常打底）
    static let aerobicEndurance1000 = SwimPlan(
        id: UUID(uuidString: "11111111-1111-1111-1111-111111110001")!,
        category: .poolSwim,
        name: "自由泳有氧耐力 1000m",
        summary: "适合作为日常有氧基础课，保持稳定划频与轻松换气，控制心率在有氧区间。",
        focus: .endurance,
        poolLength: .short25m,
        warmup: SwimStepItem(
            purpose: .work,
            stroke: .freestyle,
            goal: .distance(meters: 200),
            note: "轻松热身 · 找水感"
        ),
        blocks: [
            SwimIntervalBlock(
                title: "有氧巡航组",
                iterations: 4,
                steps: [
                    SwimStepItem(
                        purpose: .work,
                        stroke: .freestyle,
                        goal: .distance(meters: 150),
                        note: "稳定划频 · 三划一换气"
                    ),
                    SwimStepItem(
                        purpose: .recovery,
                        stroke: .choice,
                        goal: .time(seconds: 30),
                        note: "池边调整呼吸"
                    )
                ]
            )
        ],
        cooldown: SwimStepItem(
            purpose: .work,
            stroke: .breaststroke,
            goal: .distance(meters: 200),
            note: "慢速蛙泳放松"
        )
    )

    /// 2. 自由泳包干速度间歇 1500m
    static let freestyleInterval1500 = SwimPlan(
        id: UUID(uuidString: "11111111-1111-1111-1111-111111110002")!,
        category: .poolSwim,
        name: "自由泳包干间歇 1500m",
        summary: "使用 100m 包干时间训练巡航速度与抗乳酸能力，后段衔接 50m 短距离冲刺。",
        focus: .interval,
        poolLength: .short25m,
        warmup: SwimStepItem(
            purpose: .work,
            stroke: .freestyle,
            goal: .distance(meters: 300),
            note: "渐进热身 · 伸展划臂"
        ),
        blocks: [
            SwimIntervalBlock(
                title: "核心包干组（8×100m）",
                iterations: 8,
                steps: [
                    SwimStepItem(
                        purpose: .work,
                        stroke: .freestyle,
                        goal: .distanceWithTime(meters: 100, seconds: 135),
                        note: "2'15\"包干 · 控制趟速一致"
                    )
                ]
            ),
            SwimIntervalBlock(
                title: "速度冲刺组（4×50m）",
                iterations: 4,
                steps: [
                    SwimStepItem(
                        purpose: .work,
                        stroke: .freestyle,
                        goal: .distance(meters: 50),
                        note: "85% 强度提频冲刺"
                    ),
                    SwimStepItem(
                        purpose: .recovery,
                        stroke: .choice,
                        goal: .time(seconds: 40),
                        note: "充分恢复"
                    )
                ]
            )
        ],
        cooldown: SwimStepItem(
            purpose: .work,
            stroke: .choice,
            goal: .distance(meters: 200),
            note: "长划距慢游冷身"
        )
    )

    /// 3. 蛙泳技术与长划距 1200m
    static let breaststrokeTechnique1200 = SwimPlan(
        id: UUID(uuidString: "11111111-1111-1111-1111-111111110003")!,
        category: .poolSwim,
        name: "蛙泳长划距减阻 1200m",
        summary: "强化每次蹬夹后的滑行漂浮，减少每趟划水次数，重点优化 SWOLF 效率。",
        focus: .technique,
        poolLength: .short25m,
        warmup: SwimStepItem(
            purpose: .work,
            stroke: .breaststroke,
            goal: .distance(meters: 200),
            note: "轻松游 · 感受蹬夹滑行"
        ),
        blocks: [
            SwimIntervalBlock(
                title: "滑行效率分解（6×50m）",
                iterations: 6,
                steps: [
                    SwimStepItem(
                        purpose: .work,
                        stroke: .breaststroke,
                        goal: .distance(meters: 50),
                        note: "每趟数划数 · 伸直滑行2秒"
                    ),
                    SwimStepItem(
                        purpose: .recovery,
                        stroke: .choice,
                        goal: .time(seconds: 25),
                        note: "复盘刚才划水数"
                    )
                ]
            ),
            SwimIntervalBlock(
                title: "连续节奏耐力（3×200m）",
                iterations: 3,
                steps: [
                    SwimStepItem(
                        purpose: .work,
                        stroke: .breaststroke,
                        goal: .distance(meters: 200),
                        note: "匀速滑行 · 抬头早吸气"
                    ),
                    SwimStepItem(
                        purpose: .recovery,
                        stroke: .choice,
                        goal: .time(seconds: 45),
                        note: "舒缓肩腿"
                    )
                ]
            )
        ],
        cooldown: SwimStepItem(
            purpose: .work,
            stroke: .backstroke,
            goal: .distance(meters: 100),
            note: "仰泳舒展肩背"
        )
    )

    /// 4. 四式混合节奏 1600m
    static let medleyRhythm1600 = SwimPlan(
        id: UUID(uuidString: "11111111-1111-1111-1111-111111110004")!,
        category: .poolSwim,
        name: "多泳姿切换节奏 1600m",
        summary: "交替切换自由泳、仰泳与蛙泳，激活不同肌群并检验手表自动泳姿识别。",
        focus: .medley,
        poolLength: .short25m,
        warmup: SwimStepItem(
            purpose: .work,
            stroke: .choice,
            goal: .distance(meters: 300),
            note: "自由/蛙泳交替热身"
        ),
        blocks: [
            SwimIntervalBlock(
                title: "混合泳转换（4×100m）",
                iterations: 4,
                steps: [
                    SwimStepItem(
                        purpose: .work,
                        stroke: .individualMedley,
                        goal: .distance(meters: 100),
                        note: "每 25m 切换泳姿"
                    ),
                    SwimStepItem(
                        purpose: .recovery,
                        stroke: .choice,
                        goal: .time(seconds: 35),
                        note: "调整呼吸"
                    )
                ]
            ),
            SwimIntervalBlock(
                title: "泳姿分段巡航（3 轮）",
                iterations: 3,
                steps: [
                    SwimStepItem(purpose: .work, stroke: .freestyle, goal: .distance(meters: 100), note: "稳态自由泳"),
                    SwimStepItem(purpose: .work, stroke: .backstroke, goal: .distance(meters: 50), note: "仰泳放松转肩"),
                    SwimStepItem(purpose: .work, stroke: .breaststroke, goal: .distance(meters: 100), note: "蛙泳长滑行"),
                    SwimStepItem(purpose: .recovery, stroke: .choice, goal: .time(seconds: 40), note: "轮间休息")
                ]
            )
        ],
        cooldown: SwimStepItem(
            purpose: .work,
            stroke: .freestyle,
            goal: .distance(meters: 150),
            note: "慢速冷身"
        )
    )

    /// 5. 午休 30 分钟高效燃脂 800m
    static let lunchQuickBurn800 = SwimPlan(
        id: UUID(uuidString: "11111111-1111-1111-1111-111111110005")!,
        category: .poolSwim,
        name: "30分钟高效燃脂 800m",
        summary: "时间紧张时的快节奏短间歇，保持心率在线，半小时搞定高燃训练。",
        focus: .fatBurn,
        poolLength: .short25m,
        warmup: SwimStepItem(
            purpose: .work,
            stroke: .freestyle,
            goal: .distance(meters: 100),
            note: "快速进入状态"
        ),
        blocks: [
            SwimIntervalBlock(
                title: "短休高频组（12×50m）",
                iterations: 12,
                steps: [
                    SwimStepItem(purpose: .work, stroke: .freestyle, goal: .distance(meters: 50), note: "中高强度保持划频"),
                    SwimStepItem(purpose: .recovery, stroke: .choice, goal: .time(seconds: 15), note: "短休马上出发")
                ]
            )
        ],
        cooldown: SwimStepItem(
            purpose: .work,
            stroke: .breaststroke,
            goal: .distance(meters: 100),
            note: "慢游降心率"
        )
    )

    /// 6. 划手与打腿分解技术 1000m
    static let drillEfficiency1000 = SwimPlan(
        id: UUID(uuidString: "11111111-1111-1111-1111-111111110006")!,
        category: .poolSwim,
        name: "打腿划手技术分解 1000m",
        summary: "将打腿与划手拆开打磨，最后合并成完整配合游，明显改善身体流线型。",
        focus: .technique,
        poolLength: .short25m,
        warmup: SwimStepItem(
            purpose: .work,
            stroke: .freestyle,
            goal: .distance(meters: 200),
            note: "低强度热身"
        ),
        blocks: [
            SwimIntervalBlock(
                title: "打腿核心稳定（4×50m）",
                iterations: 4,
                steps: [
                    SwimStepItem(purpose: .work, stroke: .kick, goal: .distance(meters: 50), note: "扶板小幅高频鞭打"),
                    SwimStepItem(purpose: .recovery, stroke: .choice, goal: .time(seconds: 20), note: "抖腿放松")
                ]
            ),
            SwimIntervalBlock(
                title: "高肘划手练习（4×50m）",
                iterations: 4,
                steps: [
                    SwimStepItem(purpose: .work, stroke: .pull, goal: .distance(meters: 50), note: "夹板 · 高肘抱水推到底"),
                    SwimStepItem(purpose: .recovery, stroke: .choice, goal: .time(seconds: 20), note: "放松双臂")
                ]
            ),
            SwimIntervalBlock(
                title: "完整配合检验（3×100m）",
                iterations: 3,
                steps: [
                    SwimStepItem(purpose: .work, stroke: .freestyle, goal: .distance(meters: 100), note: "把抓水与打腿连贯起来"),
                    SwimStepItem(purpose: .recovery, stroke: .choice, goal: .time(seconds: 25), note: "感受每趟划数变化")
                ]
            )
        ],
        cooldown: SwimStepItem(
            purpose: .work,
            stroke: .choice,
            goal: .distance(meters: 100),
            note: "轻松放松"
        )
    )

    // MARK: - 力量与健身模板（5 套）

    /// 7. 推日 · 胸肩三头力量训练
    static let pushDayChestShoulders = SwimPlan(
        id: UUID(uuidString: "22222222-2222-2222-2222-222222220001")!,
        category: .traditionalStrength,
        name: "推日 · 胸肩三头增肌",
        summary: "经典推类三分化力量课，每组做完轻点手表切入组间休息倒计时，保持稳定容量。",
        focus: .hypertrophy,
        poolLength: .short25m,
        warmup: SwimStepItem(
            purpose: .work,
            stroke: .choice,
            goal: .time(seconds: 300),
            note: "弹力带肩袖激活 + 空杆热身",
            exerciseName: "肩袖与胸部激活",
            muscleGroup: .mobility
        ),
        blocks: [
            SwimIntervalBlock(
                title: "平板杠铃卧推（4×10）",
                iterations: 4,
                steps: [
                    SwimStepItem(
                        purpose: .work,
                        stroke: .choice,
                        goal: .open,
                        note: "沉肩收紧肩胛 · 2秒下放",
                        exerciseName: "平板杠铃卧推",
                        muscleGroup: .chest,
                        targetReps: 10,
                        targetWeightKg: 60
                    ),
                    SwimStepItem(purpose: .recovery, stroke: .choice, goal: .time(seconds: 90), note: "恢复呼吸")
                ]
            ),
            SwimIntervalBlock(
                title: "上斜哑铃卧推（4×12）",
                iterations: 4,
                steps: [
                    SwimStepItem(
                        purpose: .work,
                        stroke: .choice,
                        goal: .open,
                        note: "30度凳 · 顶峰夹胸",
                        exerciseName: "上斜哑铃卧推",
                        muscleGroup: .chest,
                        targetReps: 12,
                        targetWeightKg: 20
                    ),
                    SwimStepItem(purpose: .recovery, stroke: .choice, goal: .time(seconds: 75), note: "组间休息")
                ]
            ),
            SwimIntervalBlock(
                title: "坐姿哑铃推举（4×12）",
                iterations: 4,
                steps: [
                    SwimStepItem(
                        purpose: .work,
                        stroke: .choice,
                        goal: .open,
                        note: "核心收紧勿借力顶腰",
                        exerciseName: "坐姿哑铃推举",
                        muscleGroup: .shoulders,
                        targetReps: 12,
                        targetWeightKg: 15
                    ),
                    SwimStepItem(purpose: .recovery, stroke: .choice, goal: .time(seconds: 75), note: "放松肩部")
                ]
            ),
            SwimIntervalBlock(
                title: "绳索三头下压（3×15）",
                iterations: 3,
                steps: [
                    SwimStepItem(
                        purpose: .work,
                        stroke: .choice,
                        goal: .open,
                        note: "大臂贴紧躯干 · 底部外分",
                        exerciseName: "绳索三头下压",
                        muscleGroup: .arms,
                        targetReps: 15,
                        targetWeightKg: 25
                    ),
                    SwimStepItem(purpose: .recovery, stroke: .choice, goal: .time(seconds: 60), note: "抖臂放松")
                ]
            )
        ],
        cooldown: SwimStepItem(
            purpose: .work,
            stroke: .choice,
            goal: .time(seconds: 300),
            note: "胸大肌与三角肌静态拉伸",
            exerciseName: "上肢拉伸放松",
            muscleGroup: .mobility
        )
    )

    /// 8. 拉日 · 背部二头力量训练（特别助益自由泳高肘抱水与推水）
    static let pullDayBackBiceps = SwimPlan(
        id: UUID(uuidString: "22222222-2222-2222-2222-222222220002")!,
        category: .traditionalStrength,
        name: "拉日 · 背部与划水拉背力量",
        summary: "强化背阔肌、菱形肌与肩后束，对提升体态及自由泳/蝶泳抱水推水力量帮助极大。",
        focus: .strength,
        poolLength: .short25m,
        warmup: SwimStepItem(
            purpose: .work,
            stroke: .choice,
            goal: .time(seconds: 300),
            note: "胸椎灵活度 + 轻重量高位下拉",
            exerciseName: "背部与肩胛激活",
            muscleGroup: .mobility
        ),
        blocks: [
            SwimIntervalBlock(
                title: "宽距高位下拉 / 引体向上（4×10）",
                iterations: 4,
                steps: [
                    SwimStepItem(
                        purpose: .work,
                        stroke: .choice,
                        goal: .open,
                        note: "先下沉肩胛再屈肘拉向锁骨",
                        exerciseName: "高位下拉",
                        muscleGroup: .back,
                        targetReps: 10,
                        targetWeightKg: 50
                    ),
                    SwimStepItem(purpose: .recovery, stroke: .choice, goal: .time(seconds: 90), note: "组间恢复")
                ]
            ),
            SwimIntervalBlock(
                title: "坐姿绳索划船（4×12）",
                iterations: 4,
                steps: [
                    SwimStepItem(
                        purpose: .work,
                        stroke: .choice,
                        goal: .open,
                        note: "挺胸夹背 · 停顿1秒",
                        exerciseName: "坐姿划船",
                        muscleGroup: .back,
                        targetReps: 12,
                        targetWeightKg: 45
                    ),
                    SwimStepItem(purpose: .recovery, stroke: .choice, goal: .time(seconds: 75), note: "组间恢复")
                ]
            ),
            SwimIntervalBlock(
                title: "绳索面拉 Face Pull（3×15）",
                iterations: 3,
                steps: [
                    SwimStepItem(
                        purpose: .work,
                        stroke: .choice,
                        goal: .open,
                        note: "拉向眉心并外旋，预防游泳肩",
                        exerciseName: "绳索面拉",
                        muscleGroup: .shoulders,
                        targetReps: 15,
                        targetWeightKg: 17.5
                    ),
                    SwimStepItem(purpose: .recovery, stroke: .choice, goal: .time(seconds: 60), note: "舒缓肩袖")
                ]
            ),
            SwimIntervalBlock(
                title: "哑铃交替弯举（3×12）",
                iterations: 3,
                steps: [
                    SwimStepItem(
                        purpose: .work,
                        stroke: .choice,
                        goal: .open,
                        note: "避免借力摆身",
                        exerciseName: "哑铃弯举",
                        muscleGroup: .arms,
                        targetReps: 12,
                        targetWeightKg: 12.5
                    ),
                    SwimStepItem(purpose: .recovery, stroke: .choice, goal: .time(seconds: 60), note: "组间休息")
                ]
            )
        ],
        cooldown: SwimStepItem(
            purpose: .work,
            stroke: .choice,
            goal: .time(seconds: 300),
            note: "泡沫轴滚背与背阔肌拉伸",
            exerciseName: "背部拉伸冷身",
            muscleGroup: .mobility
        )
    )

    /// 9. 腿日 · 下肢力量与蹬壁推进
    static let legDaySwimPower = SwimPlan(
        id: UUID(uuidString: "22222222-2222-2222-2222-222222220003")!,
        category: .traditionalStrength,
        name: "腿日 · 腿臀下肢力量",
        summary: "夯实下肢基础力量与髋膝爆发力，兼顾深蹲、后链硬拉与单腿稳定。",
        focus: .strength,
        poolLength: .short25m,
        warmup: SwimStepItem(
            purpose: .work,
            stroke: .choice,
            goal: .time(seconds: 300),
            note: "髋关节绕环 + 徒手深蹲 20 次",
            exerciseName: "下肢动态热身",
            muscleGroup: .mobility
        ),
        blocks: [
            SwimIntervalBlock(
                title: "杠铃深蹲（4×8）",
                iterations: 4,
                steps: [
                    SwimStepItem(
                        purpose: .work,
                        stroke: .choice,
                        goal: .open,
                        note: "吸气腹压核心锁紧 · 膝盖对准脚尖",
                        exerciseName: "杠铃深蹲",
                        muscleGroup: .legs,
                        targetReps: 8,
                        targetWeightKg: 70
                    ),
                    SwimStepItem(purpose: .recovery, stroke: .choice, goal: .time(seconds: 120), note: "大肌群充分恢复")
                ]
            ),
            SwimIntervalBlock(
                title: "罗马尼亚硬拉（4×10）",
                iterations: 4,
                steps: [
                    SwimStepItem(
                        purpose: .work,
                        stroke: .choice,
                        goal: .open,
                        note: "屈髋后推 · 感受大腿后侧拉伸",
                        exerciseName: "罗马尼亚硬拉",
                        muscleGroup: .legs,
                        targetReps: 10,
                        targetWeightKg: 55
                    ),
                    SwimStepItem(purpose: .recovery, stroke: .choice, goal: .time(seconds: 90), note: "组间恢复")
                ]
            ),
            SwimIntervalBlock(
                title: "哑铃保加利亚分腿蹲（3×10）",
                iterations: 3,
                steps: [
                    SwimStepItem(
                        purpose: .work,
                        stroke: .choice,
                        goal: .open,
                        note: "左右腿各 10 次 · 保持骨盆稳定",
                        exerciseName: "分腿蹲",
                        muscleGroup: .legs,
                        targetReps: 10,
                        targetWeightKg: 12.5
                    ),
                    SwimStepItem(purpose: .recovery, stroke: .choice, goal: .time(seconds: 75), note: "抖腿放松")
                ]
            )
        ],
        cooldown: SwimStepItem(
            purpose: .work,
            stroke: .choice,
            goal: .time(seconds: 300),
            note: "股四头肌、腘绳肌与臀肌拉伸",
            exerciseName: "下肢拉伸冷身",
            muscleGroup: .mobility
        )
    )

    /// 10. 20分钟全身 HIIT 燃脂（纯计时自动切组，手表震动提示无需触屏）
    static let hiitFullBody20Min = SwimPlan(
        id: UUID(uuidString: "22222222-2222-2222-2222-222222220004")!,
        category: .hiit,
        name: "20分钟全身 HIIT 燃脂",
        summary: "全自动 40 秒训练 + 20 秒休息循环，手表每到点自动震动切换下一个动作，居家就能练。",
        focus: .fatBurn,
        poolLength: .short25m,
        warmup: SwimStepItem(
            purpose: .work,
            stroke: .choice,
            goal: .time(seconds: 180),
            note: "开合跳 + 原地小跑热身",
            exerciseName: "动态心肺预热",
            muscleGroup: .mobility
        ),
        blocks: [
            SwimIntervalBlock(
                title: "4 动作高燃循环（4 轮）",
                iterations: 4,
                steps: [
                    SwimStepItem(purpose: .work, stroke: .choice, goal: .time(seconds: 40), note: "节奏连贯不憋气", exerciseName: "波比跳", muscleGroup: .fullBody),
                    SwimStepItem(purpose: .recovery, stroke: .choice, goal: .time(seconds: 20), note: "下一动作：高抬腿"),
                    SwimStepItem(purpose: .work, stroke: .choice, goal: .time(seconds: 40), note: "高频抬膝摆臂", exerciseName: "原地高抬腿", muscleGroup: .fullBody),
                    SwimStepItem(purpose: .recovery, stroke: .choice, goal: .time(seconds: 20), note: "下一动作：登山跑"),
                    SwimStepItem(purpose: .work, stroke: .choice, goal: .time(seconds: 40), note: "收紧腹部压低臀部", exerciseName: "快速登山跑", muscleGroup: .core),
                    SwimStepItem(purpose: .recovery, stroke: .choice, goal: .time(seconds: 20), note: "下一动作：俯卧撑"),
                    SwimStepItem(purpose: .work, stroke: .choice, goal: .time(seconds: 40), note: "核心绷直 · 可改跪姿", exerciseName: "标准俯卧撑", muscleGroup: .chest),
                    SwimStepItem(purpose: .recovery, stroke: .choice, goal: .time(seconds: 40), note: "轮间恢复呼吸")
                ]
            )
        ],
        cooldown: SwimStepItem(
            purpose: .work,
            stroke: .choice,
            goal: .time(seconds: 180),
            note: "慢走降心率 + 全身拉伸",
            exerciseName: "心率平复拉伸",
            muscleGroup: .mobility
        )
    )

    /// 11. 游泳专项核心稳定 15 分钟（陆上辅助课）
    static let swimmerCoreStability15Min = SwimPlan(
        id: UUID(uuidString: "22222222-2222-2222-2222-222222220005")!,
        category: .core,
        name: "游泳专项核心强化 15分钟",
        summary: "专为游泳设计的抗旋转与身体流线型核心课，改善下水塌腰沉腿问题，可与游泳无缝搭配。",
        focus: .coreStability,
        poolLength: .short25m,
        warmup: SwimStepItem(
            purpose: .work,
            stroke: .choice,
            goal: .time(seconds: 120),
            note: "猫牛式脊柱活动",
            exerciseName: "脊柱与骨盆激活",
            muscleGroup: .mobility
        ),
        blocks: [
            SwimIntervalBlock(
                title: "流线型抗旋核心（3 轮）",
                iterations: 3,
                steps: [
                    SwimStepItem(purpose: .work, stroke: .choice, goal: .time(seconds: 45), note: "下腰贴紧地面 · 慢伸对侧手脚", exerciseName: "死虫式", muscleGroup: .core),
                    SwimStepItem(purpose: .recovery, stroke: .choice, goal: .time(seconds: 15), note: "换姿准备平板"),
                    SwimStepItem(purpose: .work, stroke: .choice, goal: .time(seconds: 60), note: "夹臀收腹不塌腰", exerciseName: "平板支撑", muscleGroup: .core),
                    SwimStepItem(purpose: .recovery, stroke: .choice, goal: .time(seconds: 20), note: "换姿准备侧平板"),
                    SwimStepItem(purpose: .work, stroke: .choice, goal: .time(seconds: 45), note: "左右侧交替撑起", exerciseName: "侧平板支撑", muscleGroup: .core),
                    SwimStepItem(purpose: .recovery, stroke: .choice, goal: .time(seconds: 15), note: "换姿准备陆上打腿"),
                    SwimStepItem(purpose: .work, stroke: .choice, goal: .time(seconds: 45), note: "仰卧伸直绷脚背小幅打腿", exerciseName: "陆上自由泳打腿", muscleGroup: .core),
                    SwimStepItem(purpose: .recovery, stroke: .choice, goal: .time(seconds: 30), note: "轮间放松腹部")
                ]
            )
        ],
        cooldown: SwimStepItem(
            purpose: .work,
            stroke: .choice,
            goal: .time(seconds: 120),
            note: "眼镜蛇式腹部拉伸 + 婴儿式",
            exerciseName: "核心舒缓拉伸",
            muscleGroup: .mobility
        )
    )
}
