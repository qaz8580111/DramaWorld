extends Node
## 人生事件生成器：状态驱动 + 组合文法 + 因果链。
##
## 设计目标：
## - 不读取任何事件 JSON，所有玩家事件都在运行期组合生成；
## - 「事件核 × 主体 × 场所/物件 × 时节/天气 × 严重度」构成事件文法，
##   同一事件核每次生成的标题、叙述、数值、后果都不同，因此体验上趋于无限；
## - 世界压力（健康/财富/心情/声望/年龄/账本标签/NPC 关系/世界风向）决定
##   各类事件核的权重，让事件跟着玩家当下的处境走；
## - 选项可埋下延迟后果，由 ConsequenceLedger 保管，数年后以 chain_ 事件回到玩家身上。
##
## 三类输出：
##   proc_*   常规人生事件
##   chain_*  由过去选择追讨而来的因果事件
##   ripple_* NPC 命运反向推到玩家面前的事件（婚礼/探病/背叛/葬礼）

const PLACES := [
	"集市", "河边的旧桥", "巷口", "城外的车站", "镇上的祠堂", "田埂",
	"酒馆", "码头", "旧屋的院子", "山脚下的小路", "医馆门口", "有灯的窗口",
	"打谷场", "学塾门口", "城门口", "屋后的竹林"
]

const THINGS := [
	"一篮鸡蛋", "一封折了角的信", "半袋米", "一把旧伞", "一只断了线的风筝",
	"一壶酒", "几块碎银", "一件洗得发白的衣裳", "一本没写完的册子",
	"一包草药", "一柄豁了口的小刀", "一双草鞋", "一盏裂了缝的油灯"
	]

const TIMES := [
	"开春", "梅雨季", "入夏", "秋收前", "霜降后", "年关前",
	"下雪的那几天", "一个没什么特别的午后", "天刚亮的清晨", "夜很深的时候"
]

const WEATHERS := [
	"天阴着", "刚下过雨", "风很大", "日头很毒", "起了雾", "雪还没化", "天色将晚"
]

const MONEY_PHRASES := [
	"三十文", "一两银子", "半个月的工钱", "一袋米的钱", "好几吊钱", "一笔不小的数目"
]

const SEVERITY_FACTORS := [1.0, 1.35, 1.85]
const SEVERITY_SUFFIX := [
	"",
	"事情比表面看起来更麻烦一些。",
	"这件事把你整个人都拖了进去。"
]

## 常规事件核。每个核只描述"结构"，具体人名/物件/数值每次随机组合。
const KERNELS: Array = [
	{
		"id": "birth",
		"age_min": 0,
		"age_max": 2,
		"weight": 30.0,
		"subject_role": "",
		"pressures": {"age_child": 0.5},
		"tags": ["出生"],
		"default_index": 0,
		"titles": ["出生", "第一声啼哭", "睁开眼"],
		"descs": [
			"你出生在「{place}」附近的一户人家，那天{weather}。",
			"产房里很吵，你第一次睁开眼，看见的都是陌生的脸。",
			"有人把你抱起来，你听见许多人在说话。"
		],
		"choices": [
			{
				"id": "cry_loud",
				"text": "哭声响亮",
				"outcome": "接生的人说，这孩子嗓门大，将来有精神。",
				"effects": {"constitution": [2, 5], "mood": [2, 4]},
				"tags": ["天生"]
			},
			{
				"id": "quiet",
				"text": "安静地睁着眼",
				"outcome": "你没怎么哭，只是睁着眼看这间屋子。",
				"effects": {"mood": [3, 6]},
				"tags": ["安静"]
			},
			{
				"id": "hold_finger",
				"text": "抓住大人的手指",
				"outcome": "那只手很暖，你抓了很久都没有松开。",
				"effects": {"mood": [2, 5], "reputation": [1, 3]},
				"tags": ["亲缘"],
				"npc_effects": {"scope": "家人", "opinion_delta": [5, 9]}
			},
			{
				"id": "sleep",
				"text": "只想睡觉",
				"outcome": "你很快就睡着了，屋里的人还在低声说话。",
				"effects": {"health": [2, 5], "constitution": [1, 2]},
				"tags": ["安稳"]
			}
		]
	},
	{
		"id": "family",
		"age_min": 5,
		"age_max": 120,
		"weight": 13.0,
		"subject_role": "家人",
		"pressures": {"npc_close": 1.1, "mood_low": 0.5, "age_mid": 0.5, "world:团圆": 0.6},
		"tags": ["家庭"],
		"default_index": 0,
		"titles": ["家里来信", "饭桌上的沉默", "旧屋里的灯", "有人等你回家"],
		"descs": [
			"「{npc}」托人捎信来，说家里有点事，让你抽空回去一趟。",
			"晚饭后，{time}，你和「{npc}」坐在灯下，谁都没有先开口。",
			"「{npc}」把「{thing}」放在桌上，说是留给你的。",
			"{weather}，你回到「{place}」，发现「{npc}」比记忆里老了一些。"
		],
		"choices": [
			{
				"id": "go_home",
				"text": "放下手里的事，回去一趟",
				"outcome": "你在家里待了几天，走的时候有人送到门口。",
				"effects": {"mood": [6, 11], "wealth": [-8, -3]},
				"tags": ["亲情", "情谊"],
				"npc_effects": {"scope": "target", "opinion_delta": [6, 10], "world_tag": "团圆", "world_tag_heat": [1, 2]},
				"consequences": [
					{"kind": "promise", "delay": [2, 6], "intensity": [1, 2], "chance": 0.6, "tags": ["承诺"]}
				]
			},
			{
				"id": "send_word",
				"text": "托人带句话回去",
				"outcome": "话带到了，人没到，你不知道这算不算交代。",
				"effects": {"wealth": [-4, -1], "mood": [1, 4]},
				"tags": ["客气"],
				"npc_effects": {"scope": "target", "opinion_delta": [2, 5]}
			},
			{
				"id": "take_them_in",
				"text": "把家里人接来同住",
				"outcome": "屋子一下挤了，也一下有了声音。",
				"effects": {"wealth": [-16, -9], "mood": [8, 14], "health": [-2, 2]},
				"tags": ["家庭", "担当"],
				"npc_effects": {"scope": "target", "opinion_delta": [10, 16]},
				"consequences": [
					{"kind": "promise", "delay": [3, 8], "intensity": [1, 3], "chance": 0.7, "tags": ["家庭"]}
				]
			},
			{
				"id": "later",
				"text": "说等忙完这一阵再说",
				"outcome": "你把它记在心里，日子一忙，就压到了下面。",
				"effects": {"mood": [-6, -2]},
				"tags": ["回避"],
				"npc_effects": {"scope": "target", "opinion_delta": [-7, -3]},
				"consequences": [
					{"kind": "regret", "delay": [3, 7], "intensity": [1, 2], "chance": 0.7, "tags": ["遗憾"]}
				]
			}
		]
	},
	{
		"id": "social",
		"age_min": 6,
		"age_max": 120,
		"weight": 15.0,
		"subject_role": "",
		"pressures": {"npc_close": 0.8, "world:喜事": 1.0, "world:和睦": 0.6, "reputation_high": 0.5},
		"tags": ["人情"],
		"default_index": 1,
		"titles": ["一封请柬", "有人来串门", "邻里办席", "旧识的口信"],
		"descs": [
			"「{npc}」托人送来一张请柬，说「{place}」那边要办事，想请你去。",
			"{weather}，「{npc}」提着一篮「{thing}」站在门口，说想和你聊聊近况。",
			"「{place}」今天格外热闹，许多人都在，有人问起你最近过得怎么样。"
		],
		"choices": [
			{
				"id": "attend",
				"text": "应邀前往",
				"outcome": "你去了，席间听到了不少消息，也被人拉着说了几句话。",
				"effects": {"mood": [4, 9], "wealth": [-8, -3]},
				"tags": ["情谊"],
				"npc_effects": {"scope": "target", "opinion_delta": [4, 9], "world_tag": "喜事", "world_tag_heat": [1, 2]}
			},
			{
				"id": "gift_only",
				"text": "只托人送一份礼",
				"outcome": "礼送到了，人没到，你告诉自己这样也算心意。",
				"effects": {"wealth": [-5, -2], "mood": [1, 3]},
				"tags": ["客气"]
			},
			{
				"id": "bring_family",
				"text": "带上家人一起去",
				"outcome": "你们一起去了，回来时天色已经暗了。",
				"effects": {"mood": [6, 10], "wealth": [-11, -6]},
				"tags": ["家庭", "情谊"],
				"npc_effects": {"scope": "target", "opinion_delta": [6, 11]}
			},
			{
				"id": "stay_home",
				"text": "留在家里",
				"outcome": "你没有出门，听着远处的动静，慢慢把门关上了。",
				"effects": {"mood": [-4, -1]},
				"tags": ["疏离"],
				"npc_effects": {"scope": "target", "opinion_delta": [-7, -3]}
			}
		]
	},
	{
		"id": "work",
		"age_min": 12,
		"age_max": 88,
		"weight": 16.0,
		"subject_role": "",
		"pressures": {"wealth_low": 1.2, "age_adult": 0.5, "world:兴旺": 0.6, "tag:勤劳": 0.5},
		"tags": ["生计"],
		"default_index": 3,
		"titles": ["一个差事", "有人来请", "赶工", "换了个东家"],
		"descs": [
			"「{npc}」问你最近有没有空，说「{place}」那边缺一个信得过的人。",
			"你听说上头在挑人，做得好的话，日子会比现在宽裕一些。",
			"有人愿意出钱请你做一件和「{thing}」相关的活，工期很紧。"
		],
		"choices": [
			{
				"id": "accept",
				"text": "接下这份差事",
				"outcome": "你连着忙了很久，交工时对方还算满意。",
				"effects": {"wealth": [10, 24], "health": [-9, -3], "mood": [2, 5]},
				"tags": ["勤劳"],
				"consequences": [
					{"kind": "opportunity", "delay": [2, 5], "intensity": [1, 2], "chance": 0.55, "tags": ["机会"]}
				],
				"hazard_grants": [
					{"name": "积劳成疾的身子", "kind": "body", "tags": ["病根"], "years": [3, 7], "lethality": [1, 2], "chance": 0.45, "notice": "连日赶工之后，你总觉得胸口发闷。"}
				]
			},
			{
				"id": "bargain",
				"text": "先把条件谈清楚",
				"outcome": "你把该说的都说了，最后双方都还算满意。",
				"effects": {"wealth": [6, 15], "reputation": [2, 5], "mood": [-2, 2]},
				"tags": ["精明"],
				"consequences": [
					{"kind": "debt", "delay": [3, 6], "intensity": [1, 2], "chance": 0.4, "tags": ["人情债"]}
				]
			},
			{
				"id": "team_up",
				"text": "拉上熟人一起干",
				"outcome": "两个人分担着做，累是累，但快了不少。",
				"effects": {"wealth": [8, 17], "health": [-5, -1]},
				"tags": ["情谊", "合伙"],
				"npc_effects": {"scope": "target", "opinion_delta": [5, 9]},
				"consequences": [
					{"kind": "promise", "delay": [2, 6], "intensity": [1, 2], "chance": 0.6, "tags": ["合伙"]}
				]
			},
			{
				"id": "decline",
				"text": "推掉，落个清闲",
				"outcome": "你说自己实在抽不开身，对方也没有勉强。",
				"effects": {"mood": [2, 5], "wealth": [-3, 0]},
				"tags": ["安稳"]
			}
		]
	},
	{
		"id": "money",
		"age_min": 10,
		"age_max": 110,
		"weight": 14.0,
		"subject_role": "",
		"pressures": {"wealth_low": 1.3, "tag:冒险": 0.8, "world:经济低迷": 1.0, "wealth_high": 0.5},
		"tags": ["钱财"],
		"default_index": 3,
		"titles": ["一笔意外开销", "旧账", "一袋钱", "手头紧了"],
		"descs": [
			"屋顶漏了，修一修要花「{money}」，不修的话下雨天很难熬。",
			"「{npc}」说有个稳赚不赔的买卖，只差一点本钱。",
			"你在「{place}」捡到一个钱袋，里面装得不少，四周没有人。"
		],
		"choices": [
			{
				"id": "fix_it",
				"text": "花钱把问题解决",
				"outcome": "你请人修好了，晚上终于能睡个安稳觉。",
				"effects": {"wealth": [-18, -10], "health": [2, 5], "mood": [3, 6]},
				"tags": ["现实"]
			},
			{
				"id": "do_it_yourself",
				"text": "自己动手，省下这笔",
				"outcome": "你忙了几天，手上多了几道口子，钱省下来了。",
				"effects": {"wealth": [0, 3], "health": [-5, -2], "constitution": [1, 3]},
				"tags": ["勤劳"],
				"consequences": [
					{"kind": "injury", "delay": [3, 8], "intensity": [1, 2], "chance": 0.5, "tags": ["旧伤"]}
				],
				"hazard_grants": [
					{"name": "自己动手修的房梁", "kind": "structure", "tags": ["旧屋"], "years": [4, 9], "lethality": [1, 2], "chance": 0.7, "notice": "你抬头看了看自己修的那根房梁，总觉得不太对劲。"}
				]
			},
			{
				"id": "invest",
				"text": "把钱投进去",
				"outcome": "你把钱交了出去，心里既期待又不安。",
				"effects": {"wealth": [-20, -10], "reputation": [2, 5], "mood": [2, 5]},
				"tags": ["冒险"],
				"consequences": [
					{"kind": "debt", "delay": [2, 6], "intensity": [1, 3], "chance": 0.75, "tags": ["负债"]}
				]
			},
			{
				"id": "return_it",
				"text": "把捡到的东西交给该交的人",
				"outcome": "失主连声道谢，这件事很快在附近传开了。",
				"effects": {"karma": [6, 11], "reputation": [2, 5]},
				"tags": ["善"],
				"npc_effects": {"scope": "all", "opinion_delta": [2, 4], "world_tag": "善缘", "world_tag_heat": [1, 2]},
				"consequences": [
					{"kind": "favor", "delay": [3, 9], "intensity": [1, 2], "chance": 0.6, "tags": ["善缘"]}
				]
			}
		]
	},
	{
		"id": "conflict",
		"age_min": 8,
		"age_max": 100,
		"weight": 12.0,
		"subject_role": "",
		"pressures": {"reputation_low": 1.0, "mood_low": 0.8, "world:纷争": 1.2, "npc_enemy": 1.0, "tag:直接": 0.4},
		"tags": ["冲突"],
		"default_index": 3,
		"titles": ["一句难听的话", "被误会", "两家争执", "背后的议论"],
		"descs": [
			"「{npc}」在「{place}」当着人说了你几句，话说得不好听。",
			"有人把你的事传成了另一个版本，越传越不像原来的样子。",
			"「{place}」那边起了争执，两边都拉着你，要你说句话。"
		],
		"choices": [
			{
				"id": "explain",
				"text": "当面把话说清楚",
				"outcome": "你解释了，但对方未必全信，场面总算过去了。",
				"effects": {"reputation": [2, 5], "mood": [-3, 2]},
				"tags": ["直接"],
				"npc_effects": {"scope": "target", "opinion_delta": [-9, -4]},
				"consequences": [
					{"kind": "enemy", "delay": [2, 6], "intensity": [1, 2], "chance": 0.55, "tags": ["结怨"]}
				]
			},
			{
				"id": "endure",
				"text": "忍下来，不争这一时",
				"outcome": "你什么都没说，回家后坐了很久。",
				"effects": {"karma": [4, 8], "mood": [-7, -3]},
				"tags": ["隐忍"],
				"consequences": [
					{"kind": "regret", "delay": [3, 8], "intensity": [1, 2], "chance": 0.6, "tags": ["隐忍"]}
				]
			},
			{
				"id": "fight",
				"text": "争到底",
				"outcome": "你们争得很凶，围观的人越来越多，谁也没有赢。",
				"effects": {"reputation": [-3, 4], "health": [-5, -2], "mood": [2, 7]},
				"tags": ["纷争"],
				"npc_effects": {"scope": "target", "opinion_delta": [-13, -7], "world_tag": "纷争", "world_tag_heat": [2, 3]},
				"consequences": [
					{"kind": "enemy", "delay": [1, 5], "intensity": [2, 3], "chance": 0.8, "tags": ["仇怨"]}
				],
				"hazard_grants": [
					{"name": "结下的梁子", "kind": "grudge", "tags": ["仇怨"], "years": [3, 8], "lethality": [2, 3], "chance": 0.65, "notice": "你知道，有些人不会就这么算了。"}
				]
			},
			{
				"id": "mediate",
				"text": "请人从中调解",
				"outcome": "有个说得上话的人出面，事情慢慢冷了下来。",
				"effects": {"reputation": [2, 5], "wealth": [-6, -2]},
				"tags": ["圆融"],
				"npc_effects": {"scope": "target", "opinion_delta": [3, 6]},
				"consequences": [
					{"kind": "favor", "delay": [2, 6], "intensity": [1, 2], "chance": 0.5, "tags": ["人情"]}
				]
			}
		]
	},
	{
		"id": "opportunity",
		"age_min": 16,
		"age_max": 100,
		"weight": 13.0,
		"subject_role": "",
		"pressures": {"age_adult": 0.6, "reputation_high": 0.6, "world:兴旺": 0.8, "tag:冒险": 0.4},
		"tags": ["机会"],
		"default_index": 3,
		"titles": ["一次远行", "学门手艺", "新的门路", "别人递来的机会"],
		"descs": [
			"有人告诉你，去「{place}」能见到不一样的人，只是路远。",
			"「{npc}」愿意教你一门手艺，但要从头做起，费时间。",
			"一条从前没想过的门路摆在你面前，做成了日子会变样。"
		],
		"choices": [
			{
				"id": "seize",
				"text": "抓住机会",
				"outcome": "你把手里的事放下，去试了一回。",
				"effects": {"mood": [6, 13], "wealth": [-16, -8], "reputation": [3, 7]},
				"tags": ["冒险"],
				"consequences": [
					{"kind": "opportunity", "delay": [2, 6], "intensity": [1, 3], "chance": 0.7, "tags": ["机会"]}
				]
			},
			{
				"id": "learn",
				"text": "沉下心学一门手艺",
				"outcome": "你学得很慢，但每一天都比昨天多会一点。",
				"effects": {"constitution": [1, 4], "reputation": [3, 7], "wealth": [-11, -4]},
				"tags": ["学识"],
				"consequences": [
					{"kind": "fame", "delay": [4, 9], "intensity": [1, 3], "chance": 0.65, "tags": ["手艺"]}
				]
			},
			{
				"id": "partner",
				"text": "找个信得过的人一起做",
				"outcome": "有人一起分担，事情没那么让人害怕。",
				"effects": {"wealth": [-9, -4], "mood": [4, 9]},
				"tags": ["合伙", "情谊"],
				"npc_effects": {"scope": "target", "opinion_delta": [5, 10]},
				"consequences": [
					{"kind": "promise", "delay": [2, 6], "intensity": [1, 2], "chance": 0.65, "tags": ["合伙"]}
				]
			},
			{
				"id": "refuse",
				"text": "想想还是算了",
				"outcome": "你没有动，日子还是原来的样子。",
				"effects": {"mood": [-2, 2], "wealth": [0, 3]},
				"tags": ["安稳"],
				"consequences": [
					{"kind": "regret", "delay": [3, 9], "intensity": [1, 2], "chance": 0.5, "tags": ["错过"]}
				]
			}
		]
	},
	{
		"id": "health",
		"age_min": 1,
		"age_max": 120,
		"weight": 9.0,
		"subject_role": "",
		"pressures": {"health_low": 1.6, "age_old": 1.0, "age_elder": 1.3, "world:疾病": 1.2, "tag:硬撑": 0.8},
		"tags": ["身体"],
		"default_index": 0,
		"titles": ["身体不对劲", "旧伤又疼", "一场高烧", "夜里的咳嗽"],
		"descs": [
			"你近来总觉得身上不太对劲，做什么都提不起力气。",
			"旧伤又疼了起来，{weather}的时候尤其明显。",
			"你烧了一夜，第二天起床时头还是沉的。"
		],
		"choices": [
			{
				"id": "doctor",
				"text": "去看医生，认真治",
				"outcome": "大夫说发现得不算晚，你按时吃药，慢慢稳住了。",
				"effects": {"health": [8, 14], "wealth": [-13, -7]},
				"tags": ["现实"]
			},
			{
				"id": "endure",
				"text": "硬撑过去",
				"outcome": "你嘴上说没事，夜里却睡不安稳。",
				"effects": {"health": [-13, -7], "constitution": [1, 4], "mood": [-3, 0]},
				"tags": ["硬撑"],
				"consequences": [
					{"kind": "injury", "delay": [2, 8], "intensity": [1, 3], "chance": 0.7, "tags": ["病根"]}
				],
				"hazard_grants": [
					{"name": "没治利索的病根", "kind": "body", "tags": ["病根"], "years": [4, 10], "lethality": [1, 2], "chance": 0.6, "notice": "病是扛过去了，但身体里像留下了一颗没响的雷。"}
				]
			},
			{
				"id": "family_care",
				"text": "让家人照顾",
				"outcome": "有人替你记着吃药的时间，日子没那么难熬。",
				"effects": {"health": [4, 9], "mood": [2, 5], "wealth": [-5, -2]},
				"tags": ["亲情"],
				"npc_effects": {"scope": "target", "opinion_delta": [3, 7]}
			},
			{
				"id": "rest",
				"text": "把活放下，歇一阵",
				"outcome": "你歇了半个月，再起身时，腿还是有点软。",
				"effects": {"health": [3, 7], "wealth": [-8, -3], "mood": [1, 4]},
				"tags": ["休养"]
			}
		]
	},
	{
		"id": "emotion",
		"age_min": 10,
		"age_max": 110,
		"weight": 12.0,
		"subject_role": "",
		"pressures": {"mood_low": 1.4, "tag:隐忍": 0.6, "tag:思念": 0.8, "world:哀悼": 0.8},
		"tags": ["心事"],
		"default_index": 1,
		"titles": ["夜里想起的人", "一封旧信", "说不出的孤独", "有人等你回家"],
		"descs": [
			"夜里很静，你忽然想起一个很久没见的人。",
			"你翻到一封旧信，字迹已经有些淡了。",
			"「{npc}」在门口留了话，说晚些时候会来。"
		],
		"choices": [
			{
				"id": "visit",
				"text": "去找他，把话说完",
				"outcome": "你们把很多年没说的话说完了。",
				"effects": {"mood": [9, 15], "wealth": [-6, -2]},
				"tags": ["情谊"],
				"npc_effects": {"scope": "target", "opinion_delta": [6, 12]},
				"consequences": [
					{"kind": "promise", "delay": [2, 7], "intensity": [1, 2], "chance": 0.5, "tags": ["约定"]}
				]
			},
			{
				"id": "swallow",
				"text": "把话咽回去",
				"outcome": "你最终什么也没说，把灯关了。",
				"effects": {"mood": [-7, -2]},
				"tags": ["隐忍"],
				"consequences": [
					{"kind": "regret", "delay": [4, 10], "intensity": [1, 3], "chance": 0.7, "tags": ["遗憾"]}
				]
			},
			{
				"id": "write",
				"text": "写下来，但不寄出去",
				"outcome": "你写了很长一页，写完也没有寄出去。",
				"effects": {"mood": [3, 7]},
				"tags": ["故事"]
			},
			{
				"id": "drink",
				"text": "找朋友喝一杯",
				"outcome": "你们喝到很晚，说了许多不着边际的话。",
				"effects": {"mood": [5, 9], "health": [-3, -1]},
				"tags": ["情谊"],
				"npc_effects": {"scope": "target", "opinion_delta": [3, 6]}
			}
		]
	},
	{
		"id": "nature",
		"age_min": 1,
		"age_max": 120,
		"weight": 11.0,
		"subject_role": "",
		"pressures": {"age_adult": 0.4, "wealth_low": 0.6, "world:疾病": 0.4, "tag:勤劳": 0.4},
		"tags": ["天时"],
		"default_index": 1,
		"titles": ["一场大雨", "久旱", "收成不错", "第一场雪"],
		"descs": [
			"雨下了一整夜，屋顶和院墙都在响；地里还有没收回来的东西。",
			"天一直不下雨，水缸见了底，大家都在等。",
			"今年的收成比往年好，院子里堆得满满当当。"
		],
		"choices": [
			{
				"id": "harvest",
				"text": "冒雨抢收",
				"outcome": "你淋得透湿，但该收的都收回来了。",
				"effects": {"wealth": [9, 17], "health": [-9, -3], "constitution": [1, 2]},
				"tags": ["勤劳"],
				"consequences": [
					{"kind": "injury", "delay": [3, 7], "intensity": [1, 2], "chance": 0.5, "tags": ["劳损"]}
				],
				"hazard_grants": [
					{"name": "一变天就疼的腿", "kind": "body", "tags": ["旧伤"], "years": [4, 9], "lethality": [1, 2], "chance": 0.5, "notice": "那场雨之后，你的腿一到变天就疼。"}
				]
			},
			{
				"id": "wait",
				"text": "待在家里等雨停",
				"outcome": "你听着雨声，把门关好，等它自己停。",
				"effects": {"health": [2, 5], "wealth": [-6, -1], "mood": [1, 3]},
				"tags": ["安稳"]
			},
			{
				"id": "help_neighbor",
				"text": "去帮邻里搭把手",
				"outcome": "你帮了几家，回来时天已经黑了。",
				"effects": {"health": [-4, -1], "karma": [6, 11]},
				"tags": ["善"],
				"npc_effects": {"scope": "target", "opinion_delta": [6, 11], "world_tag": "善缘", "world_tag_heat": [1, 2]},
				"consequences": [
					{"kind": "favor", "delay": [2, 7], "intensity": [1, 2], "chance": 0.65, "tags": ["人情"]}
				]
			},
			{
				"id": "rest",
				"text": "趁这个机会歇一歇",
				"outcome": "你难得什么都不做，睡了个好觉。",
				"effects": {"health": [4, 8], "mood": [3, 7], "wealth": [-3, 0]},
				"tags": ["休养"]
			}
		]
	},
	{
		"id": "travel",
		"age_min": 16,
		"age_max": 100,
		"weight": 10.0,
		"subject_role": "",
		"pressures": {"mood_low": 0.8, "world:流动": 1.0, "reputation_high": 0.5, "wealth_high": 0.5},
		"tags": ["远行"],
		"default_index": 1,
		"titles": ["一趟远门", "路费", "异乡的夜", "有人同路"],
		"descs": [
			"有人提到「{place}」那边的光景，你听着，心里动了一下。",
			"去一趟要花「{money}」，你算了算手里的余钱。",
			"{weather}，你在一处不熟的屋檐下过了一夜。"
		],
		"choices": [
			{
				"id": "go",
				"text": "收拾行李，去一趟",
				"outcome": "你走了很远，见到了没见过的天色。",
				"effects": {"mood": [6, 12], "wealth": [-15, -7], "reputation": [1, 4]},
				"tags": ["远行"],
				"consequences": [
					{"kind": "opportunity", "delay": [2, 7], "intensity": [1, 2], "chance": 0.6, "tags": ["见闻"]}
				]
			},
			{
				"id": "stay",
				"text": "留在原地",
				"outcome": "你把行李又放了回去，日子照旧。",
				"effects": {"mood": [-3, 1], "wealth": [0, 3]},
				"tags": ["安稳"]
			},
			{
				"id": "companion",
				"text": "找个伴一起走",
				"outcome": "路上有人说话，远路也没那么难熬。",
				"effects": {"mood": [5, 10], "wealth": [-10, -5]},
				"tags": ["情谊"],
				"npc_effects": {"scope": "target", "opinion_delta": [5, 10]},
				"consequences": [
					{"kind": "promise", "delay": [2, 6], "intensity": [1, 2], "chance": 0.6, "tags": ["同行"]}
				]
			},
			{
				"id": "turn_back",
				"text": "走到半路又折回来",
				"outcome": "你在半路停了很久，最后还是回了头。",
				"effects": {"mood": [-5, -1], "health": [-3, 0]},
				"tags": ["遗憾"],
				"consequences": [
					{"kind": "regret", "delay": [3, 9], "intensity": [1, 2], "chance": 0.55, "tags": ["未竟"]}
				]
			}
		]
	},
	{
		"id": "daily",
		"age_min": 4,
		"age_max": 120,
		"weight": 14.0,
		"subject_role": "",
		"pressures": {"mood_low": 0.5},
		"tags": ["日常"],
		"default_index": 1,
		"titles": ["平静的一天", "一件小事", "旧物", "窗外的声音"],
		"descs": [
			"这一天没有发生什么大事，你只是照常起床、做事、吃饭。",
			"你翻出一件很久没碰的旧物，上面落了一层灰。",
			"窗外有孩子跑过，笑声传得很远，你听了一会儿。"
		],
		"choices": [
			{
				"id": "tidy",
				"text": "把旧物整理一遍",
				"outcome": "你擦干净它，放在看得见的地方。",
				"effects": {"mood": [4, 9], "karma": [2, 4]},
				"tags": ["怀旧"]
			},
			{
				"id": "walk",
				"text": "出门走一走",
				"outcome": "你沿着熟悉的路走了一圈，天色很好。",
				"effects": {"health": [2, 5], "mood": [3, 7]},
				"tags": ["日常"]
			},
			{
				"id": "sleep",
				"text": "好好睡一觉",
				"outcome": "你睡得比平时沉，醒来时已经过了晌午。",
				"effects": {"health": [4, 8], "mood": [2, 4]},
				"tags": ["休养"]
			},
			{
				"id": "remember",
				"text": "想起某个人",
				"outcome": "你想起那个人，忽然很想知道他现在过得怎么样。",
				"effects": {"mood": [2, 6]},
				"tags": ["思念"],
				"npc_effects": {"scope": "target", "opinion_delta": [3, 7]}
			}
		]
	},
	{
		"id": "loss",
		"age_min": 35,
		"age_max": 120,
		"weight": 8.0,
		"subject_role": "家人",
		"pressures": {"age_mid": 0.6, "age_old": 1.0, "world:哀悼": 1.5, "npc_close": 1.2},
		"tags": ["离别"],
		"default_index": 0,
		"titles": ["讣告", "空下来的屋子", "最后一程", "旧照片"],
		"descs": [
			"「{npc}」走了。消息传来时，你正在「{place}」。",
			"你走进那间屋子，家具还在，声音没有了。",
			"{time}，你翻出一张旧照片，背面写着几个已经模糊的字。"
		],
		"choices": [
			{
				"id": "attend",
				"text": "去送最后一程",
				"outcome": "你站在人群后面，忽然觉得有些话再也没机会说了。",
				"effects": {"mood": [-7, -2], "karma": [4, 8]},
				"tags": ["哀悼", "情谊"],
				"npc_effects": {"scope": "target", "opinion_delta": [4, 8], "world_tag": "哀悼", "world_tag_heat": [1, 2]},
				"consequences": [
					{"kind": "grief", "delay": [2, 6], "intensity": [1, 3], "chance": 0.65, "tags": ["余哀"]}
				]
			},
			{
				"id": "handle",
				"text": "帮着操办后事",
				"outcome": "你忙了几天，累得说不出话，但事情办得体面。",
				"effects": {"wealth": [-12, -6], "mood": [-4, 1], "reputation": [2, 6]},
				"tags": ["担当", "善"],
				"consequences": [
					{"kind": "favor", "delay": [3, 8], "intensity": [1, 2], "chance": 0.55, "tags": ["人情"]}
				]
			},
			{
				"id": "shut_in",
				"text": "关起门来，谁也不见",
				"outcome": "你把门关上，在屋里坐了一整天。",
				"effects": {"mood": [-11, -5], "health": [-2, 0]},
				"tags": ["隐忍"],
				"consequences": [
					{"kind": "grief", "delay": [3, 8], "intensity": [2, 3], "chance": 0.7, "tags": ["心结"]}
				]
			},
			{
				"id": "talk",
				"text": "找个人说说话",
				"outcome": "你把一些旧事讲了出来，讲完心里空了一块。",
				"effects": {"mood": [-2, 3], "wealth": [-3, 0]},
				"tags": ["情谊"],
				"npc_effects": {"scope": "target", "opinion_delta": [3, 7]}
			}
		]
	}
]

## 危机事件核：死神来了式致死事件。与常规核一起参与加权抽取，但每个选项都带致死概率。
##
## 结构约定：
## - "peril": true 标记，事件 id 用 "peril_" 前缀，便于统计与调试；
## - "hazard_tags"：玩家身上匹配标签的隐患越多，致死判定越狠（化学反应）；
## - "dangers"：凶器词库，注入 {danger} 占位符，让每次死法组合不同；
## - 描述用 {hazard_line} 占位符：有隐患时引用来源（几年前的那次选择），无隐患用通用句；
## - 4 个选项按致死概率分梯度：谨慎(0) / 低危(~0.05) / 中危(~0.13) / 高危(~0.24)，
##   高危选项收益更大，形成"赌一把"的抉择张力；default 指向低危项，超时不至于太冤；
## - death_outcome 是完整死因文本，生成期已填充好全部占位符。
const PERIL_KERNELS: Array = [
	{
		"id": "crib_peril",
		"peril": true,
		"age_min": 0,
		"age_max": 6,
		"weight": 13.0,
		"subject_role": "家人",
		"hazard_tags": ["病根"],
		"pressures": {"health_low": 1.2, "world:疾病": 1.2},
		"tags": ["危机", "幼年"],
		"default_index": 1,
		"titles": ["高烧的夜", "小脸烧得通红", "咳个不停", "一口气没上来"],
		"descs": [
			"{weather}，你突然烧了起来，小脸烫得吓人。{npc}摸了摸你的额头，眉头皱了起来。",
			"半夜里你咳醒了，哭声很弱。{time}，屋里的人点起灯，低声商量要不要连夜去医馆。{hazard_line}",
			"你不知道把什么东西塞进了嘴里，喉咙卡住了，脸憋得青紫。{npc}慌了神，抱着你往门口冲。"
		],
		"choices": [
			{
				"id": "cry_loud",
				"text": "扯着嗓子哭，哭到所有人都听见",
				"outcome": "你的哭声撕开了夜色。{npc}一咬牙，背起你就往医馆跑，总算赶上了。",
				"effects": {"mood": [1, 3], "health": [1, 3]},
				"tags": ["天生"],
				"death_risk": 0.0
			},
			{
				"id": "whimper",
				"text": "昏昏沉沉地哼唧",
				"outcome": "你哼唧了一夜。天亮时烧退了些，你捡回了一条命。",
				"effects": {"health": [-4, -1]},
				"tags": ["硬撑"],
				"death_risk": 0.06,
				"death_outcome": "{npc}说小孩子烧烧就好，再等等看——等到鸡叫时，你已经浑身发烫，没了动静。去医馆的路那么短，却没能走完。"
			},
			{
				"id": "herbal",
				"text": "被灌下一碗土方草药",
				"outcome": "那碗药苦得你直哭，黑乎乎的，倒也真把烧压了下去。",
				"effects": {"health": [1, 4], "mood": [-2, 0]},
				"tags": ["土法"],
				"death_risk": 0.12,
				"death_outcome": "土方没能压住病势。{weather}，你在襁褓里慢慢安静下来，小手松开了，再也没有醒来。"
			},
			{
				"id": "silent",
				"text": "安安静静，不哭不闹",
				"outcome": "你的安静让大人以为无碍。可你硬是凭着一口气，自己扛了过来。",
				"effects": {"constitution": [1, 3]},
				"tags": ["安静"],
				"death_risk": 0.20,
				"death_outcome": "你不哭不闹，大人以为你睡着了。等{npc}察觉不对把你抱起来时，你的身体已经凉了。{time}，屋里的灯亮了一整夜。"
			}
		]
	},
	{
		"id": "child_play",
		"peril": true,
		"age_min": 5,
		"age_max": 14,
		"weight": 10.0,
		"subject_role": "",
		"hazard_tags": ["病根", "旧伤"],
		"dangers": ["河心的暗流", "岸边的碎瓷片", "水底的乱石", "老树最细的那根枝桠"],
		"pressures": {"age_child": 0.8, "health_low": 0.5},
		"tags": ["危机", "幼年"],
		"default_index": 1,
		"titles": ["冰面上的笑声", "河滩边的午后", "高处的风景", "孩子们的赌约"],
		"descs": [
			"{time}，{weather}。你和几个孩子跑到村外，冰面在脚下咔咔作响。{hazard_line}",
			"河水看着不深，同伴们都下去了，回头喊你。{danger}藏在水底，谁也看不见。",
			"那棵老树比屋顶还高。孩子们打赌谁爬得最高，赌注是一把炒豆子。"
		],
		"choices": [
			{
				"id": "watch",
				"text": "在岸边看着就好",
				"outcome": "你蹲在岸边看了一下午，回家时鞋子还是干的。",
				"effects": {"mood": [-2, 1]},
				"tags": ["安稳"],
				"death_risk": 0.0
			},
			{
				"id": "edge",
				"text": "只在边沿试探两下",
				"outcome": "你踩着边沿走了两圈，心怦怦跳，赶紧退了回来。",
				"effects": {"mood": [1, 4]},
				"tags": ["小心"],
				"death_risk": 0.05,
				"death_outcome": "你以为边沿是安全的。冰面裂开时你离岸边只有两步，可冰冷的河水一瞬间就抽走了你全身的力气。"
			},
			{
				"id": "join",
				"text": "跟着大家一起玩",
				"outcome": "你们闹到天黑才散，回家挨了一顿骂，但笑得肚子疼。",
				"effects": {"mood": [4, 8], "health": [-2, 1]},
				"tags": ["情谊", "冒险"],
				"death_risk": 0.12,
				"death_outcome": "{danger}就在那儿等着。你一头栽下去，水面迅速合拢。等大人闻讯跑来，{place}的水面只剩一圈圈涟漪。",
				"hazard_grants": [
					{"name": "呛水落下的咳疾", "kind": "body", "tags": ["病根"], "years": [4, 9], "lethality": [1, 2], "chance": 0.5, "notice": "那次落水之后，你一到夜里就咳。"}
				]
			},
			{
				"id": "dare",
				"text": "赢下那个赌约",
				"outcome": "你爬得最高，炒豆子全归你。同伴们的眼神让你美了好几天。",
				"effects": {"mood": [6, 10], "reputation": [1, 3]},
				"tags": ["冒险"],
				"death_risk": 0.22,
				"death_outcome": "{danger}咔嚓一声断了。你从高处坠落，后脑磕在树根的石头上，眼前的天光一下子就灭了。炒豆子撒了一地。"
			}
		]
	},
	{
		"id": "street_accident",
		"peril": true,
		"age_min": 12,
		"age_max": 100,
		"weight": 9.0,
		"subject_role": "",
		"hazard_tags": ["仇怨", "旧伤"],
		"dangers": ["檐下悬着的冰锥", "墙边立着的石磨", "斜插着的扁担", "门槛上凸起的铁钉"],
		"pressures": {"npc_enemy": 1.2, "world:纷争": 0.8, "health_low": 0.4},
		"tags": ["危机", "意外"],
		"default_index": 1,
		"titles": ["门前那一滑", "结冰的清晨", "失控的板车", "从天而降的东西"],
		"descs": [
			"{weather}，你匆匆出门。巷口有人随手泼了一盆水，夜里的寒气把它冻成了一面镜子。{hazard_line}",
			"一辆满载的板车在下坡处脱了缰，直直朝你冲来。{hazard_line}",
			"{time}，你路过{place}，头顶的{danger}在风里轻轻晃。"
		],
		"choices": [
			{
				"id": "detour",
				"text": "宁可绕远路",
				"outcome": "你多走了一刻钟，鞋袜干干净净。",
				"effects": {"mood": [-1, 1]},
				"tags": ["小心"],
				"death_risk": 0.0
			},
			{
				"id": "hug_wall",
				"text": "贴着墙根慢慢走",
				"outcome": "你扶着墙一点点挪过去，有惊无险。",
				"effects": {"mood": [1, 3]},
				"tags": ["小心"],
				"death_risk": 0.05,
				"death_outcome": "墙根的阴影里积着暗冰。你脚下一滑，整个人向后仰倒，后脑正磕在台阶的棱角上。雪地上洇开一小片暗红。"
			},
			{
				"id": "hurry",
				"text": "赶时间，快步过去",
				"outcome": "你一路小跑冲了过去，回头看了两眼，心有余悸。",
				"effects": {"mood": [2, 4], "wealth": [0, 3]},
				"tags": ["冒险"],
				"death_risk": 0.13,
				"death_outcome": "你一脚踩上那片结冰的水渍，身体腾空，正撞在{danger}上。{weather}，街上还没有行人。"
			},
			{
				"id": "sprint",
				"text": "跑起来，时间不等人",
				"outcome": "你跑得飞快，什么都没发生。你甚至笑了一声。",
				"effects": {"mood": [3, 6], "wealth": [1, 5]},
				"tags": ["冒险", "直接"],
				"death_risk": 0.24,
				"death_outcome": "你跑得太急，脚下猛地一滑。天旋地转之间，你撞上了{danger}。有人听见声响推窗看了一眼，又缩了回去。"
			}
		]
	},
	{
		"id": "work_accident",
		"peril": true,
		"age_min": 14,
		"age_max": 90,
		"weight": 9.0,
		"subject_role": "",
		"hazard_tags": ["旧屋", "旧伤", "病根"],
		"dangers": ["那根松动的房梁", "堆着的砖石", "生锈的铁钩", "受惊的牲口"],
		"pressures": {"tag:勤劳": 0.8, "wealth_low": 0.8, "health_low": 0.6},
		"tags": ["危机", "生计"],
		"default_index": 1,
		"titles": ["房梁的呻吟", "赶工的那个午后", "手里的家什", "上工的时辰"],
		"descs": [
			"{weather}，你爬上高处干活，头顶的木头发出细微的声响。{hazard_line}",
			"工期赶得紧，你已经连着忙了好几天，握着家什的手有些发抖。{hazard_line}",
			"那头牲口今天格外躁，缰绳在你掌心勒出红印。"
		],
		"choices": [
			{
				"id": "check",
				"text": "先停下来检查一遍",
				"outcome": "你放下活计检查了一圈，果然有两处不对劲。这一天白费了，但人是全乎的。",
				"effects": {"wealth": [-4, -1], "mood": [1, 3]},
				"tags": ["小心"],
				"death_risk": 0.0
			},
			{
				"id": "rope",
				"text": "系好绳子再上去",
				"outcome": "多费了一炷香的工夫，但脚踩上去心里踏实。",
				"effects": {"wealth": [-2, 0], "mood": [1, 2]},
				"tags": ["务实"],
				"death_risk": 0.05,
				"death_outcome": "绳子系得很牢，可{danger}塌下来的时候，绳子只来得及让你荡了半圈。你撞在墙上，手里的家什落了一地。"
			},
			{
				"id": "push_through",
				"text": "咬牙干完再说",
				"outcome": "你赶在收工前做完了，东家的脸色好看了些。你的手抖了一整夜。",
				"effects": {"wealth": [6, 12], "health": [-6, -2]},
				"tags": ["勤劳", "硬撑"],
				"death_risk": 0.13,
				"death_outcome": "{danger}毫无征兆地砸落下来，你甚至没来得及抬头。{time}，工地上的人都停下了手里的活。",
				"hazard_grants": [
					{"name": "落下的腰伤", "kind": "body", "tags": ["旧伤"], "years": [4, 8], "lethality": [1, 2], "chance": 0.5, "notice": "从高处下来后，你的腰一直隐隐作痛。"}
				]
			},
			{
				"id": "race_dark",
				"text": "抢在天黑前收工",
				"outcome": "你抢在天黑前收了工，多拿了半份工钱。",
				"effects": {"wealth": [9, 16], "health": [-7, -3]},
				"tags": ["冒险", "勤劳"],
				"death_risk": 0.24,
				"death_outcome": "你脚下一空，从高处跌落，{danger}跟着塌了下来。有人听见声响跑来时，你已经没了气息，手里还攥着那半份工钱。"
			}
		]
	},
	{
		"id": "violence",
		"peril": true,
		"age_min": 10,
		"age_max": 100,
		"weight": 7.0,
		"subject_role": "",
		"hazard_tags": ["仇怨"],
		"dangers": ["一根浸了水的枣木棍", "一把豁了口的短刀", "半块砖头", "一条粗麻绳"],
		"pressures": {"npc_enemy": 2.0, "world:纷争": 1.2, "reputation_low": 0.5},
		"tags": ["危机", "仇怨"],
		"default_index": 1,
		"titles": ["夜路上的脚步声", "堵在巷口的人", "一杯不对劲的酒"],
		"descs": [
			"{time}，你独自走在回家的路上，身后不知何时跟上了脚步声。{hazard_line}",
			"{npc}堵在{place}，眼神阴沉：「我们终于又见面了。」{hazard_line}",
			"酒桌上，有人热情地给你满上一杯。{weather}，酒馆里人声嘈杂，没人注意那只手在杯口停了停。"
		],
		"choices": [
			{
				"id": "crowd",
				"text": "绕去人多的地方",
				"outcome": "你在人堆里站了很久，直到那股寒意散去。",
				"effects": {"mood": [-2, 0]},
				"tags": ["小心"],
				"death_risk": 0.0
			},
			{
				"id": "walk_fast",
				"text": "加快脚步，不回头",
				"outcome": "你一路不敢回头，推开家门时后背全湿了。",
				"effects": {"mood": [-3, -1], "health": [-1, 1]},
				"tags": ["回避"],
				"death_risk": 0.06,
				"death_outcome": "黑暗里伸出{danger}。你后脑一麻，倒在路边，再也没能爬起来。天亮才有人发现你。"
			},
			{
				"id": "ask",
				"text": "停下来问个清楚",
				"outcome": "对方盯着你看了很久，忽然笑了，转身走进夜色里。你不知道这算不算完了。",
				"effects": {"mood": [-2, 1], "reputation": [1, 3]},
				"tags": ["直接"],
				"death_risk": 0.14,
				"death_outcome": "对方等的就是你停下。混乱中有什么冰凉的东西捅进了你的身体。{place}的夜很静，血流得很慢，没有人经过。"
			},
			{
				"id": "strike_first",
				"text": "先下手为强",
				"outcome": "你先动了手，对方落荒而逃。你站在原地喘了很久，手一直在抖。",
				"effects": {"reputation": [2, 5], "mood": [1, 4], "health": [-4, -1]},
				"tags": ["纷争", "直接"],
				"death_risk": 0.26,
				"death_outcome": "你冲了上去，可对方不是一个人。{danger}从背后落下来。你倒在雪地里，听着脚步声四散远去，眼前一点点黑下去。"
			}
		]
	},
	{
		"id": "food_water",
		"peril": true,
		"age_min": 3,
		"age_max": 120,
		"weight": 8.0,
		"subject_role": "",
		"hazard_tags": ["病根"],
		"pressures": {"wealth_low": 1.0, "health_low": 0.8, "world:疾病": 0.8},
		"tags": ["危机", "身体"],
		"default_index": 1,
		"titles": ["隔夜的饭菜", "那口水的味道", "别人送来的吃食"],
		"descs": [
			"米缸见了底，{thing}放了好些天，闻着有一丝怪味。{hazard_line}",
			"{weather}，你渴极了，路边溪涧的水看着还算清亮。",
			"有人送来一些吃食，放了一夜。你犹豫要不要吃。{hazard_line}"
		],
		"choices": [
			{
				"id": "throw",
				"text": "倒掉，宁可饿一顿",
				"outcome": "你把东西倒了，饿着肚子睡了一觉。",
				"effects": {"wealth": [-2, 0], "mood": [-1, 1], "health": [0, 2]},
				"tags": ["小心"],
				"death_risk": 0.0
			},
			{
				"id": "reheat",
				"text": "热透了再吃",
				"outcome": "你把它们滚了一遍又一遍，吃完没什么事。",
				"effects": {"mood": [1, 2]},
				"tags": ["务实"],
				"death_risk": 0.05,
				"death_outcome": "热透也没能救你。当天夜里你开始上吐下泻，烧得说胡话。{time}，屋里没有人能扶你起来。"
			},
			{
				"id": "pick",
				"text": "挑没坏的部分吃",
				"outcome": "你仔细挑拣了一遍，把看着还行的吃了。味道怪怪的，但填了肚子。",
				"effects": {"wealth": [0, 2], "health": [-2, 0]},
				"tags": ["节俭"],
				"death_risk": 0.12,
				"death_outcome": "当天夜里你开始上吐下泻，烧得说胡话。几天后人们才发现你没了声息，桌上还放着没吃完的那一点。"
			},
			{
				"id": "eat_all",
				"text": "照吃不误，哪有那么娇气",
				"outcome": "你吃得干干净净，抹了抹嘴。居然真的没事。",
				"effects": {"mood": [2, 5], "wealth": [0, 2]},
				"tags": ["硬撑"],
				"death_risk": 0.20,
				"death_outcome": "你吃得干干净净。半夜腹部绞痛如绞，冷汗湿透了被褥。天亮了，你没能睁开眼。"
			}
		]
	},
	{
		"id": "weather_peril",
		"peril": true,
		"age_min": 2,
		"age_max": 120,
		"weight": 8.0,
		"subject_role": "",
		"hazard_tags": ["旧伤", "病根"],
		"pressures": {"world:疾病": 0.6, "health_low": 0.8, "wealth_low": 0.5},
		"tags": ["危机", "天时"],
		"default_index": 1,
		"titles": ["暴雨夜", "雪下得封了门", "炸雷落下时", "河水涨上岸来"],
		"descs": [
			"暴雨下了一天一夜，河水涨上岸来。{weather}，有人喊着往高处跑。{hazard_line}",
			"雪封了门，屋里的炭快烧完了，寒气从墙缝里钻进来。{hazard_line}",
			"雷声越来越近，你还在{place}，来不及赶回去了。"
		],
		"choices": [
			{
				"id": "flee_first",
				"text": "第一时间往高处躲",
				"outcome": "你什么也没带，第一个到了高处。身后传来房屋倒塌的闷响。",
				"effects": {"wealth": [-8, -3], "mood": [-2, 1]},
				"tags": ["小心"],
				"death_risk": 0.0
			},
			{
				"id": "pack",
				"text": "收拾东西再走",
				"outcome": "你抓了最要紧的几样，出门时水已经没过了脚面。",
				"effects": {"wealth": [-4, -1], "mood": [-1, 1]},
				"tags": ["务实"],
				"death_risk": 0.06,
				"death_outcome": "你多收拾了一袋米，就差那一袋米的工夫。门槛外水深过膝，你倒在自家门口，被水卷走了。"
			},
			{
				"id": "valuables",
				"text": "带上值钱的东西",
				"outcome": "你抱着箱子深一脚浅一脚地挪到了高处，箱子保住了。",
				"effects": {"wealth": [0, 3], "health": [-3, -1]},
				"tags": ["贪财"],
				"death_risk": 0.13,
				"death_outcome": "你抱着箱子晚了一步。浑浊的水漫过胸口时，你才发现脚已经够不到地了。箱子先沉了下去。"
			},
			{
				"id": "go_back",
				"text": "回去拿落下的东西",
				"outcome": "你冲回去抢了那件东西出来，身后轰然一声。你不敢回头。",
				"effects": {"wealth": [1, 4], "mood": [1, 3]},
				"tags": ["冒险"],
				"death_risk": 0.24,
				"death_outcome": "你转身回去的那几步，成了最后几步。屋顶在风雨中塌落，把你留在了那场暴雨里。"
			}
		]
	},
	{
		"id": "old_fall",
		"peril": true,
		"age_min": 60,
		"age_max": 120,
		"weight": 10.0,
		"subject_role": "",
		"hazard_tags": ["旧伤", "病根"],
		"pressures": {"age_old": 1.0, "age_elder": 1.4, "health_low": 1.0},
		"tags": ["危机", "身体"],
		"default_index": 1,
		"titles": ["夜起的那一跤", "台阶前的眩晕", "换了季的老腿", "院里没干完的活"],
		"descs": [
			"夜里你起身倒水，眼前忽然一黑。{hazard_line}",
			"{weather}，{place}的台阶上结着一层薄霜，你的腿已经不听使唤了。{hazard_line}",
			"换季了，旧伤疼得厉害，你还是想着把院里的活干完。"
		],
		"choices": [
			{
				"id": "call_help",
				"text": "喊人来扶一把",
				"outcome": "你喊了一声，有人披着衣裳出来扶你。你嘴上说着没事，心里知道自己老了。",
				"effects": {"mood": [1, 3]},
				"tags": ["服老"],
				"death_risk": 0.0
			},
			{
				"id": "wall",
				"text": "扶着墙慢慢挪",
				"outcome": "你扶着墙一点点挪完了那段路，坐下来喘了很久。",
				"effects": {"mood": [0, 2], "health": [-1, 1]},
				"tags": ["小心"],
				"death_risk": 0.07,
				"death_outcome": "墙扶到一半没了。你伸手去够门框，够了个空。这一跤摔得很重，你躺在原地看着天慢慢亮起来，没能等到人来。"
			},
			{
				"id": "rest_push",
				"text": "歇口气，自己撑着干",
				"outcome": "你歇一会儿干一会儿，总算把活做完了。腰直不起来了。",
				"effects": {"wealth": [1, 4], "health": [-5, -2], "mood": [1, 3]},
				"tags": ["硬撑"],
				"death_risk": 0.15,
				"death_outcome": "你弯下腰，就没能再直起来。{time}，家里人发现你倒在院子里，手还保持着干活的样子。"
			},
			{
				"id": "deny_old",
				"text": "不服老，照常干",
				"outcome": "你咬着牙把活干完了，像年轻时一样。晚上你疼得没睡着，但心里痛快。",
				"effects": {"mood": [3, 6], "health": [-6, -2]},
				"tags": ["硬撑", "冒险"],
				"death_risk": 0.28,
				"death_outcome": "脚下一滑，你摔倒在台阶下。这一跤摔得很重。你躺在原地，看着天一点点暗下去，想起了许多年前的事，然后什么也想不起来了。"
			}
		]
	}
]

## 因果事件模板：过去选择埋下的后果到期时使用。
const FOLLOWUP_TEMPLATES := {
	"debt": {
		"titles": ["旧账找上门", "债主来了", "一笔没还完的钱"],
		"descs": [
			"「{years_ago}」年前，你因为「{source_event}」选了「{source_choice}」。今天有人找上门，说那笔账还差一截。",
			"{weather}，「{npc}」在「{place}」拦住你，提起当年那件事，语气不太客气。"
		],
		"default_index": 0,
		"choices": [
			{"id": "pay", "text": "把钱还上，了结此事", "outcome": "你把钱点清递过去，对方数了两遍才走。", "effects": {"wealth": [-24, -13], "mood": [3, 7], "reputation": [2, 5]}, "tags": ["现实"]},
			{"id": "negotiate", "text": "商量着分期还", "outcome": "你们说定了一个日子，对方脸色不太好，但点了头。", "effects": {"wealth": [-9, -4], "mood": [-4, 0], "reputation": [1, 3]}, "tags": ["精明"], "consequences": [{"kind": "debt", "delay": [2, 5], "intensity": [1, 2], "chance": 0.6, "tags": ["旧债"]}]},
			{"id": "dodge", "text": "躲着不见", "outcome": "你绕了几条巷子，还是觉得背后有人看着。", "effects": {"mood": [-9, -3], "reputation": [-4, -1]}, "tags": ["回避"], "consequences": [{"kind": "enemy", "delay": [2, 6], "intensity": [1, 3], "chance": 0.65, "tags": ["纠缠"]}]},
			{"id": "ask_help", "text": "找熟人搭把手", "outcome": "有人替你说了几句，事情缓了一缓。", "effects": {"wealth": [-5, -2], "mood": [1, 4]}, "tags": ["情谊"], "npc_effects": {"scope": "target", "opinion_delta": [3, 7]}}
		]
	},
	"injury": {
		"titles": ["旧伤犯了", "身体撑不住了", "多年前落下的毛病"],
		"descs": [
			"当年「{source_event}」之后，你选了「{source_choice}」。那点伤一直没真正好过，今天又发作了。",
			"「{years_ago}」年前留下的毛病，在「{weather}」的日子里找上门来。"
		],
		"default_index": 0,
		"choices": [
			{"id": "treat", "text": "认真治，不再拖", "outcome": "大夫皱着眉看了很久，最后还是开了方子。", "effects": {"health": [10, 17], "wealth": [-15, -8]}, "tags": ["现实"]},
			{"id": "bear", "text": "咬牙撑着", "outcome": "你照旧干活，只是动作比从前慢了些。", "effects": {"health": [-15, -8], "mood": [-5, -1]}, "tags": ["硬撑"], "consequences": [{"kind": "injury", "delay": [2, 6], "intensity": [2, 3], "chance": 0.6, "tags": ["恶化"]}]},
			{"id": "rest", "text": "把手里的活放下", "outcome": "你躺了几天，窗外的活计一件件被人接走。", "effects": {"health": [6, 10], "wealth": [-10, -4], "mood": [1, 4]}, "tags": ["休养"]},
			{"id": "care", "text": "让家里人照看", "outcome": "有人按时端药来，你忽然觉得欠了他们许多。", "effects": {"health": [5, 9], "mood": [3, 7], "wealth": [-6, -3]}, "tags": ["亲情"], "npc_effects": {"scope": "target", "opinion_delta": [4, 8]}}
		]
	},
	"promise": {
		"titles": ["当年的约定", "有人替故人来了", "一句话，记了很多年"],
		"descs": [
			"「{years_ago}」年前，你因为「{source_event}」说了「{source_choice}」。今天有人把这句话带了回来。",
			"「{npc}」在「{place}」等你，说是受人所托，来问一件旧事。"
		],
		"default_index": 0,
		"choices": [
			{"id": "honor", "text": "照着当年的约定做", "outcome": "你把答应过的事做完，心里轻了一块。", "effects": {"wealth": [-14, -7], "mood": [6, 11], "karma": [5, 9]}, "tags": ["守信"], "npc_effects": {"scope": "target", "opinion_delta": [8, 13]}, "consequences": [{"kind": "favor", "delay": [3, 8], "intensity": [1, 2], "chance": 0.55, "tags": ["善缘"]}]},
			{"id": "explain", "text": "解释当年的难处", "outcome": "你说完，对方沉默了一会儿，说他也只是来问一声。", "effects": {"mood": [-3, 2], "karma": [1, 4]}, "tags": ["直接"], "npc_effects": {"scope": "target", "opinion_delta": [-2, 3]}},
			{"id": "refuse", "text": "说那都是过去的事了", "outcome": "对方点了点头，转身走了，你站在原地很久。", "effects": {"mood": [-8, -3], "karma": [-5, -1]}, "tags": ["疏离"], "npc_effects": {"scope": "target", "opinion_delta": [-9, -4]}, "consequences": [{"kind": "regret", "delay": [2, 7], "intensity": [1, 2], "chance": 0.6, "tags": ["愧疚"]}]},
			{"id": "partial", "text": "能做多少做多少", "outcome": "你尽力补上了一部分，剩下的没有再说。", "effects": {"wealth": [-8, -4], "mood": [2, 5], "karma": [2, 5]}, "tags": ["现实"]}
		]
	},
	"enemy": {
		"titles": ["结下的怨找上门", "有人在背后动手脚", "旧仇未了"],
		"descs": [
			"「{years_ago}」年前的那场「{source_event}」，你选了「{source_choice}」。这笔账，对方一直记着。",
			"{weather}，你在「{place}」被人拦住，对方提起从前的事。"
		],
		"default_index": 0,
		"choices": [
			{"id": "settle", "text": "主动把话说开", "outcome": "你低了头，对方看了你很久，最后什么也没说。", "effects": {"mood": [-3, 2], "karma": [4, 8], "reputation": [1, 4]}, "tags": ["和解"], "npc_effects": {"scope": "target", "opinion_delta": [8, 14]}, "consequences": [{"kind": "favor", "delay": [2, 6], "intensity": [1, 2], "chance": 0.5, "tags": ["化怨"]}]},
			{"id": "fight", "text": "再来一次，谁怕谁", "outcome": "你们又动了手，这次围观的人少了，动静却更大。", "effects": {"health": [-9, -3], "reputation": [-3, 3], "mood": [2, 6]}, "tags": ["纷争"], "consequences": [{"kind": "enemy", "delay": [1, 4], "intensity": [2, 3], "chance": 0.75, "tags": ["死结"]}]},
			{"id": "leave", "text": "搬走，离得远远的", "outcome": "你换了个住处，夜里还是会被脚步声惊醒。", "effects": {"wealth": [-14, -7], "mood": [-6, -1]}, "tags": ["远走"]},
			{"id": "authority", "text": "找说得上话的人评理", "outcome": "有人出面调停，事情压下去了，但没真正了结。", "effects": {"wealth": [-8, -3], "reputation": [2, 5]}, "tags": ["圆融"], "npc_effects": {"scope": "target", "opinion_delta": [2, 6]}}
		]
	},
	"grief": {
		"titles": ["旧人入梦", "那间屋子还空着", "说不出口的告别"],
		"descs": [
			"「{years_ago}」年前，你因为「{source_event}」选了「{source_choice}」。有些话，至今没有说出口。",
			"{time}，你梦见「{npc}」，醒来后屋里很静。"
		],
		"default_index": 0,
		"choices": [
			{"id": "visit_grave", "text": "去坟前坐一会儿", "outcome": "你把想说的话说完了，风把纸灰吹得很远。", "effects": {"mood": [5, 10], "karma": [3, 7], "wealth": [-4, -1]}, "tags": ["哀悼"]},
			{"id": "keep_busy", "text": "找事做，不去想", "outcome": "你把自己填得很满，可是一停下来，还是会想。", "effects": {"health": [-4, -1], "mood": [-5, 0]}, "tags": ["隐忍"], "consequences": [{"kind": "grief", "delay": [2, 6], "intensity": [1, 2], "chance": 0.5, "tags": ["心结"]}]},
			{"id": "talk_family", "text": "和家里人说起他", "outcome": "你们一起说了很久，屋里的灯一直亮着。", "effects": {"mood": [4, 8], "health": [1, 3]}, "tags": ["亲情"], "npc_effects": {"scope": "target", "opinion_delta": [4, 8]}},
			{"id": "write", "text": "把旧事写下来", "outcome": "你写完最后一个字，把册子合上。", "effects": {"mood": [3, 7], "karma": [2, 4]}, "tags": ["故事"]}
		]
	},
	"favor": {
		"titles": ["有人来还情", "当年帮过的人", "一份迟到的回报"],
		"descs": [
			"「{years_ago}」年前，你因为「{source_event}」选了「{source_choice}」。今天有人记着这份情，找上门来。",
			"「{npc}」带着「{thing}」站在门口，说是来还当年的人情。"
		],
		"default_index": 0,
		"choices": [
			{"id": "accept_gift", "text": "收下这份心意", "outcome": "你收下了，对方像是了了一桩心事。", "effects": {"wealth": [8, 16], "mood": [4, 8]}, "tags": ["情谊"], "npc_effects": {"scope": "target", "opinion_delta": [5, 10]}},
			{"id": "decline_gift", "text": "推辞不用", "outcome": "你摆摆手，对方却更敬重你几分。", "effects": {"karma": [5, 9], "mood": [3, 6], "reputation": [2, 5]}, "tags": ["善"], "npc_effects": {"scope": "target", "opinion_delta": [7, 12]}, "consequences": [{"kind": "favor", "delay": [3, 8], "intensity": [1, 2], "chance": 0.6, "tags": ["善缘"]}]},
			{"id": "ask_return", "text": "请他以后也帮别人", "outcome": "对方愣了愣，然后认真点了头。", "effects": {"karma": [7, 12], "reputation": [3, 6]}, "tags": ["善"], "npc_effects": {"scope": "all", "opinion_delta": [1, 3], "world_tag": "善缘", "world_tag_heat": [1, 2]}},
			{"id": "use_it", "text": "请他在关键处搭把手", "outcome": "你开了口，对方想了想，答应了。", "effects": {"mood": [2, 5], "reputation": [1, 4]}, "tags": ["务实"], "npc_effects": {"scope": "target", "opinion_delta": [3, 6]}, "consequences": [{"kind": "promise", "delay": [2, 5], "intensity": [1, 2], "chance": 0.55, "tags": ["人情债"]}]}
		]
	},
	"fame": {
		"titles": ["名字被更多人记住了", "有人慕名而来", "名声带来的麻烦"],
		"descs": [
			"「{years_ago}」年前，你因为「{source_event}」选了「{source_choice}」。这门本事，如今有了些名头。",
			"{weather}，有陌生人找到「{place}」，说想见一见你。"
		],
		"default_index": 0,
		"choices": [
			{"id": "accept_role", "text": "接下这份看重", "outcome": "你被推到了人前，日子一下忙了起来。", "effects": {"reputation": [4, 9], "wealth": [6, 13], "health": [-5, -1]}, "tags": ["担当"], "consequences": [{"kind": "promise", "delay": [2, 6], "intensity": [1, 2], "chance": 0.6, "tags": ["责任"]}]},
			{"id": "stay_low", "text": "婉拒，继续过自己的日子", "outcome": "你把门关小了些，日子重新安静。", "effects": {"mood": [4, 8], "reputation": [-2, 1]}, "tags": ["安稳"]},
			{"id": "teach", "text": "把手艺教给别人", "outcome": "你收了几个人，院子里又热闹起来。", "effects": {"karma": [5, 10], "reputation": [2, 5], "wealth": [-4, 0]}, "tags": ["学识"], "npc_effects": {"scope": "all", "opinion_delta": [1, 3]}, "consequences": [{"kind": "favor", "delay": [3, 8], "intensity": [1, 2], "chance": 0.55, "tags": ["师恩"]}]},
			{"id": "profit", "text": "趁机把价钱抬高", "outcome": "你赚了一笔，也听见有人在背后嘀咕。", "effects": {"wealth": [12, 20], "reputation": [-4, -1], "mood": [1, 4]}, "tags": ["精明"], "consequences": [{"kind": "enemy", "delay": [2, 6], "intensity": [1, 2], "chance": 0.55, "tags": ["非议"]}]}
		]
	},
	"opportunity": {
		"titles": ["当年的门路开花了", "一个迟来的机会", "有人还记得你会这个"],
		"descs": [
			"「{years_ago}」年前，你因为「{source_event}」选了「{source_choice}」。当年那点付出，今天有人记起来了。",
			"「{npc}」在「{place}」找到你，说有个去处，正缺一个做过这事的人。"
		],
		"default_index": 0,
		"choices": [
			{"id": "take", "text": "答应下来", "outcome": "你收拾了行李，心里久违地有点热。", "effects": {"wealth": [10, 20], "reputation": [3, 7], "health": [-5, -1]}, "tags": ["冒险"], "consequences": [{"kind": "debt", "delay": [3, 7], "intensity": [1, 2], "chance": 0.4, "tags": ["投入"]}]},
			{"id": "part", "text": "只做一部分", "outcome": "你量力而行，赚得不多，也没有搭进去。", "effects": {"wealth": [4, 9], "mood": [2, 5]}, "tags": ["务实"]},
			{"id": "recommend", "text": "把机会让给别人", "outcome": "你推荐了一个更合适的人，对方记下了。", "effects": {"karma": [5, 10], "reputation": [2, 5]}, "tags": ["善"], "npc_effects": {"scope": "target", "opinion_delta": [6, 12]}, "consequences": [{"kind": "favor", "delay": [2, 7], "intensity": [1, 2], "chance": 0.6, "tags": ["人情"]}]},
			{"id": "decline", "text": "说自己做不动了", "outcome": "你摆摆手，看着那人走远。", "effects": {"mood": [-4, 1]}, "tags": ["安稳"], "consequences": [{"kind": "regret", "delay": [3, 8], "intensity": [1, 2], "chance": 0.5, "tags": ["错过"]}]}
		]
	},
	"regret": {
		"titles": ["旧事重提", "如果当年", "一直没放下的那件事"],
		"descs": [
			"「{years_ago}」年前，你因为「{source_event}」选了「{source_choice}」。这件事偶尔还会在夜里回来。",
			"{time}，你又想起那一年，想起自己没说出口的那句话。"
		],
		"default_index": 0,
		"choices": [
			{"id": "make_amends", "text": "想办法补上", "outcome": "你去找了当事人，把能补的都补了。", "effects": {"mood": [5, 10], "karma": [4, 9], "wealth": [-8, -4]}, "tags": ["担当"], "consequences": [{"kind": "favor", "delay": [2, 6], "intensity": [1, 2], "chance": 0.5, "tags": ["善缘"]}]},
			{"id": "accept", "text": "承认那就是自己", "outcome": "你不再和它争，心里反而松了一点。", "effects": {"mood": [4, 9], "health": [1, 3]}, "tags": ["和解"]},
			{"id": "bury", "text": "压下去，不再提", "outcome": "你把念头按回原处，继续过日子。", "effects": {"mood": [-5, -1]}, "tags": ["隐忍"], "consequences": [{"kind": "regret", "delay": [2, 6], "intensity": [1, 2], "chance": 0.5, "tags": ["心结"]}]},
			{"id": "tell", "text": "讲给别人听", "outcome": "你讲完，听的人叹了一句，你也轻了些。", "effects": {"mood": [3, 7], "constitution": [0, 2]}, "tags": ["故事"], "npc_effects": {"scope": "target", "opinion_delta": [3, 6]}}
		]
	},
	"luck": {
		"titles": ["意外的好运", "白捡的便宜", "一件没想到的喜事"],
		"descs": [
			"「{years_ago}」年前，你因为「{source_event}」选了「{source_choice}」。今天运气忽然转了个弯。",
			"{weather}，你在「{place}」遇见一件让人想笑的事。"
		],
		"default_index": 0,
		"choices": [
			{"id": "enjoy", "text": "收下这份好运", "outcome": "你笑了一路，回去时脚步都轻。", "effects": {"mood": [7, 13], "wealth": [5, 12]}, "tags": ["好运"]},
			{"id": "share", "text": "分给身边的人", "outcome": "你把好处分了出去，屋里都是说话声。", "effects": {"mood": [5, 9], "karma": [4, 8], "wealth": [-3, 0]}, "tags": ["善"], "npc_effects": {"scope": "all", "opinion_delta": [2, 4], "world_tag": "喜事", "world_tag_heat": [1, 2]}},
			{"id": "plan", "text": "拿它去做件更大的事", "outcome": "你没有留着，把它押了出去。", "effects": {"wealth": [-8, -3], "reputation": [1, 4]}, "tags": ["冒险"], "consequences": [{"kind": "debt", "delay": [2, 6], "intensity": [1, 2], "chance": 0.5, "tags": ["风险"]}]},
			{"id": "ignore", "text": "当作没发生", "outcome": "你照常过日子，好运也就过去了。", "effects": {"mood": [1, 4]}, "tags": ["日常"]}
		]
	}
}

## NPC 命运反向推到玩家面前的事件。kind 由 NPC 命运节点指定。
const RIPPLE_TEMPLATES := {
	"wedding": {
		"titles": ["一场喜事", "红纸贴上了门"],
		"descs": ["「{npc}」要成家了，托人给你送来一张请柬。", "「{place}」挂起了红纸，「{npc}」托人问你有没有空。"],
		"default_index": 1,
		"choices": [
			{"id": "attend", "text": "去喝这杯喜酒", "outcome": "你坐在席间，听着笑声，也跟着喝了几杯。", "effects": {"mood": [6, 12], "wealth": [-9, -4]}, "tags": ["情谊"], "npc_effects": {"scope": "target", "opinion_delta": [7, 12], "world_tag": "喜事", "world_tag_heat": [1, 3]}},
			{"id": "gift", "text": "送一份礼，人不到", "outcome": "礼送到了，对方回了一句客气话。", "effects": {"wealth": [-5, -2], "mood": [1, 4]}, "tags": ["客气"], "npc_effects": {"scope": "target", "opinion_delta": [2, 5]}},
			{"id": "bring_family", "text": "带上家人一起过去", "outcome": "你们坐满了一桌，散席时天已经黑了。", "effects": {"mood": [8, 14], "wealth": [-12, -6]}, "tags": ["家庭"], "npc_effects": {"scope": "target", "opinion_delta": [9, 14]}},
			{"id": "skip", "text": "推说自己不方便", "outcome": "你把请柬收进抽屉，没有再去。", "effects": {"mood": [-4, 0]}, "tags": ["疏离"], "npc_effects": {"scope": "target", "opinion_delta": [-8, -3]}}
		]
	},
	"visit": {
		"titles": ["有人病倒了", "床前的话"],
		"descs": ["听说「{npc}」病倒了，已经在床上躺了些日子。", "「{npc}」让人捎话来，说想见见熟人。"],
		"default_index": 0,
		"choices": [
			{"id": "go", "text": "去看看他", "outcome": "你在床边坐了半天，说了些不痛不痒的话。", "effects": {"mood": [-2, 3], "health": [-2, 0]}, "tags": ["情谊"], "npc_effects": {"scope": "target", "opinion_delta": [7, 12]}},
			{"id": "send_medicine", "text": "托人送点药过去", "outcome": "药送到了，你不知道有没有用。", "effects": {"wealth": [-8, -3], "mood": [1, 4]}, "tags": ["善"], "npc_effects": {"scope": "target", "opinion_delta": [4, 8]}, "consequences": [{"kind": "favor", "delay": [2, 6], "intensity": [1, 2], "chance": 0.5, "tags": ["人情"]}]},
			{"id": "wait", "text": "等他好起来再说", "outcome": "你想着总会有机会，就先把这件事放下了。", "effects": {"mood": [-3, 1]}, "tags": ["回避"], "consequences": [{"kind": "regret", "delay": [2, 6], "intensity": [1, 2], "chance": 0.6, "tags": ["错过"]}]},
			{"id": "ignore", "text": "当作没听说", "outcome": "你照常过日子，只是偶尔会想起这件事。", "effects": {"mood": [-5, -1]}, "tags": ["疏离"], "npc_effects": {"scope": "target", "opinion_delta": [-9, -4]}}
		]
	},
	"betrayal": {
		"titles": ["背后的一刀", "信不过的人"],
		"descs": ["「{npc}」在背后动了手脚，你的事被搅黄了。", "你后来才知道，「{npc}」把你的话原样传给了别人。"],
		"default_index": 0,
		"choices": [
			{"id": "confront", "text": "当面问个清楚", "outcome": "对方先是躲，后来索性不装了。", "effects": {"mood": [-5, 0], "reputation": [1, 4]}, "tags": ["直接"], "npc_effects": {"scope": "target", "opinion_delta": [-14, -8]}, "consequences": [{"kind": "enemy", "delay": [1, 5], "intensity": [1, 3], "chance": 0.6, "tags": ["结怨"]}]},
			{"id": "break", "text": "从此断交", "outcome": "你把这个人从日子里划掉了。", "effects": {"mood": [-4, 1], "karma": [1, 4]}, "tags": ["疏离"], "npc_effects": {"scope": "target", "opinion_delta": [-20, -10], "world_tag": "纷争", "world_tag_heat": [1, 2]}},
			{"id": "endure", "text": "先忍下来，看清还有谁", "outcome": "你什么都没说，只是开始留意身边的人。", "effects": {"mood": [-7, -2], "reputation": [1, 3]}, "tags": ["隐忍"], "consequences": [{"kind": "regret", "delay": [2, 7], "intensity": [1, 2], "chance": 0.5, "tags": ["心结"]}]},
			{"id": "forgive", "text": "算了，各走各的路", "outcome": "你摆了摆手，这件事就没有再提。", "effects": {"mood": [2, 6], "karma": [4, 8]}, "tags": ["和解"], "npc_effects": {"scope": "target", "opinion_delta": [3, 7]}}
		]
	},
	"funeral": {
		"titles": ["讣告", "送他最后一程"],
		"descs": ["「{npc}」走了。消息传来时，你正在「{place}」。", "有人来报信，说「{npc}」已经不在了。"],
		"default_index": 0,
		"choices": [
			{"id": "attend", "text": "去吊唁", "outcome": "你站在人群后面，听着纸钱烧起来的声响。", "effects": {"mood": [-7, -2], "karma": [3, 7]}, "tags": ["哀悼"], "npc_effects": {"scope": "target", "opinion_delta": [4, 8], "world_tag": "哀悼", "world_tag_heat": [1, 3]}, "consequences": [{"kind": "grief", "delay": [2, 6], "intensity": [1, 3], "chance": 0.6, "tags": ["余哀"]}]},
			{"id": "handle", "text": "帮着操办后事", "outcome": "你忙前忙后，直到最后一捧土落下。", "effects": {"wealth": [-12, -6], "mood": [-4, 1], "reputation": [2, 6]}, "tags": ["担当"], "consequences": [{"kind": "favor", "delay": [3, 8], "intensity": [1, 2], "chance": 0.5, "tags": ["人情"]}]},
			{"id": "shut", "text": "关起门来", "outcome": "你没有去，在屋里坐了一整天。", "effects": {"mood": [-11, -4]}, "tags": ["隐忍"], "consequences": [{"kind": "grief", "delay": [2, 7], "intensity": [2, 3], "chance": 0.65, "tags": ["心结"]}]},
			{"id": "send_money", "text": "托人随一份礼", "outcome": "钱送到了，人没到，你不知道这算不算送别。", "effects": {"wealth": [-7, -3], "mood": [-3, 1]}, "tags": ["客气"]}
		]
	}
}

var _rng: RandomNumberGenerator
var _seq: int = 0
var _last_kernel_id: String = ""
## 累计生成的事件数，供调试与冒烟测试观察。
var generated_count: int = 0


func reset_run() -> void:
	_rng = RNGService.stream("procedural_events")
	_seq = 0
	_last_kernel_id = ""
	generated_count = 0


## 常规事件：按世界压力给事件核加权，再组合出具体内容。
## 危机核与常规核共用同一个候选池：危机事件的权重同样受世界状态调制，
## 低健康、高仇怨、纷争世界风向下，死神会更频繁地敲玩家的门。
func generate(age: int) -> EventDefinition:
	if _rng == null:
		reset_run()

	var eligible: Array = []
	var weights: Array[float] = []
	var total := 0.0

	for item in KERNELS + PERIL_KERNELS:
		var kernel: Dictionary = item
		if age < int(kernel.get("age_min", 0)) or age > int(kernel.get("age_max", 120)):
			continue
		if str(kernel.get("id", "")) == _last_kernel_id:
			continue
		var weight := _kernel_weight(kernel)
		if weight <= 0.0:
			continue
		eligible.append(kernel)
		weights.append(weight)
		total += weight

	# 避免连续同类导致候选为空时，放宽"不重复"限制。
	if eligible.is_empty():
		for item in KERNELS + PERIL_KERNELS:
			var kernel: Dictionary = item
			if age < int(kernel.get("age_min", 0)) or age > int(kernel.get("age_max", 120)):
				continue
			var weight := _kernel_weight(kernel)
			if weight <= 0.0:
				continue
			eligible.append(kernel)
			weights.append(weight)
			total += weight

	if eligible.is_empty():
		return null

	var roll := _rng.randf_range(0.0, total)
	var chosen: Dictionary = eligible[eligible.size() - 1]
	for index in range(eligible.size()):
		roll -= weights[index]
		if roll <= 0.0:
			chosen = eligible[index]
			break

	_last_kernel_id = str(chosen.get("id", ""))
	var severity := _roll_severity()
	var context := _compose_context(chosen)
	# 危机核用独立前缀，烟测与调试日志里一眼可辨。
	var prefix := "peril" if bool(chosen.get("peril", false)) else "proc"
	var event := _assemble_event(chosen, context, severity, prefix, str(chosen.get("id", "x")), age, [])
	generated_count += 1
	return event


## 因果事件：由 ConsequenceLedger 到期的后果生成。
func generate_followup(age: int, consequence: Dictionary) -> EventDefinition:
	if _rng == null:
		reset_run()

	var kind := str(consequence.get("kind", "regret"))
	var raw_template: Variant = FOLLOWUP_TEMPLATES.get(kind, FOLLOWUP_TEMPLATES.get("regret"))
	if not (raw_template is Dictionary):
		return null
	var template: Dictionary = raw_template

	var context := _compose_context({})
	context["source_event"] = str(consequence.get("source_event_title", "一件旧事"))
	context["source_choice"] = str(consequence.get("source_choice_text", "当时的那个选择"))
	context["years_ago"] = str(maxi(1, age - int(consequence.get("created_age", age))))

	var npc_id := str(consequence.get("npc_id", ""))
	if not npc_id.is_empty():
		var npc := NpcWorld.get_npc(npc_id)
		if not npc.is_empty():
			context["npc"] = str(npc.get("name", context.get("npc", "熟人")))
			context["npc_id"] = npc_id
			context["npc_role"] = str(npc.get("role", "邻里"))

	var severity := clampi(int(consequence.get("intensity", 1)), 1, 3)
	var extra_tags: Array = []
	var raw_tags: Variant = consequence.get("tags", [])
	if raw_tags is Array:
		for tag in raw_tags:
			extra_tags.append(str(tag))

	var event := _assemble_event(template, context, severity, "chain", kind, age, extra_tags)
	generated_count += 1
	return event


## 涟漪事件：NPC 命运推到玩家面前的婚礼/探病/背叛/葬礼。
func generate_ripple(kind: String, npc_id: String, npc_name: String, age: int) -> EventDefinition:
	if _rng == null:
		reset_run()

	var raw_template: Variant = RIPPLE_TEMPLATES.get(kind, RIPPLE_TEMPLATES.get("visit"))
	if not (raw_template is Dictionary):
		return null
	var template: Dictionary = raw_template

	var context := _compose_context({})
	context["npc"] = npc_name if not npc_name.is_empty() else str(context.get("npc", "熟人"))
	context["npc_id"] = npc_id
	var npc := NpcWorld.get_npc(npc_id)
	if not npc.is_empty():
		context["npc_role"] = str(npc.get("role", "邻里"))

	var severity := _rng.randi_range(2, 3)
	var event := _assemble_event(template, context, severity, "ripple", kind, age, [])
	generated_count += 1
	return event


func _assemble_event(
	template: Dictionary,
	context: Dictionary,
	severity: int,
	prefix: String,
	kind_name: String,
	age: int,
	extra_tags: Array
) -> EventDefinition:
	var event := EventDefinition.new()
	_seq += 1
	event.id = "%s_%s_%d_%d" % [prefix, kind_name, age, _seq]
	event.age_min = age
	event.age_max = age
	event.weight = 0.0
	event.once = false
	event.cooldown = 0

	event.title = _pick_text(template.get("titles", []), context, "一件小事")
	var description := _pick_text(template.get("descs", []), context, "")
	description = _append_severity(description, severity)
	# 有一定概率把最近的某个选择拼进叙述，形成"前后呼应"。
	description = _maybe_recall(description)
	event.description = description

	var template_tags: Variant = template.get("tags", [])
	if template_tags is Array:
		for tag in template_tags:
			event.tags.append(str(tag))
	for tag in extra_tags:
		var text := str(tag)
		if text.is_empty() or event.tags.has(text):
			continue
		event.tags.append(text)

	var raw_choices: Array = template.get("choices", [])
	for raw_choice in raw_choices:
		if raw_choice is Dictionary:
			event.choices.append(_build_choice(raw_choice, context, severity))

	# 保证固定 4 个选项：不足补中性项，超出截断。
	while event.choices.size() > 4:
		event.choices.pop_back()
	var fill_index := 0
	while event.choices.size() < 4:
		var fill := EventChoiceDefinition.new()
		fill.id = "auto_fill_%d" % (fill_index + 1)
		fill.text = "先放一放，看看再说"
		fill.outcome = "你没有立刻做出反应，让事情先停在那里。"
		fill.effects = {"mood": 1}
		fill.tags.append("观望")
		event.choices.append(fill)
		fill_index += 1

	var default_index := int(template.get("default_index", event.choices.size() - 1))
	default_index = clampi(default_index, 0, event.choices.size() - 1)
	event.default_choice_id = event.choices[default_index].id
	return event


func _build_choice(raw: Dictionary, context: Dictionary, severity: int) -> EventChoiceDefinition:
	var choice := EventChoiceDefinition.new()
	choice.id = str(raw.get("id", "auto"))
	choice.text = _fill(str(raw.get("text", "")), context)
	choice.outcome = _fill(str(raw.get("outcome", "")), context)

	var choice_tags: Variant = raw.get("tags", [])
	if choice_tags is Array:
		for tag in choice_tags:
			choice.tags.append(str(tag))

	var raw_effects: Variant = raw.get("effects", {})
	choice.effects = _resolve_effects(raw_effects, severity)

	var raw_npc_effects: Variant = raw.get("npc_effects", {})
	choice.npc_effects = _resolve_npc_effects(raw_npc_effects, context)

	var raw_consequences: Variant = raw.get("consequences", [])
	choice.consequences = _resolve_consequences(raw_consequences, context, severity)

	# 致死字段：death_outcome 在生成期就填充好占位符，
	# 这样 EventDirector 结算时拿到的死因已经包含 NPC/环境/凶器的具体组合。
	choice.death_risk = clampf(float(raw.get("death_risk", 0.0)), 0.0, 1.0)
	choice.death_outcome = _fill(str(raw.get("death_outcome", "")), context)

	var raw_hazards: Variant = raw.get("hazard_grants", [])
	if raw_hazards is Array:
		for item in raw_hazards:
			if item is Dictionary:
				choice.hazard_grants.append(item.duplicate(true))
	return choice


## 压力评估：把玩家当前状态与账本/世界/NPC 关系折算成 0~1.5 的强度。
func _pressure(term: String) -> float:
	var stats := GameState.stats
	var health := float(stats.get("health", 50.0))
	var mood := float(stats.get("mood", 50.0))
	var wealth := float(stats.get("wealth", 0.0))
	var reputation := float(stats.get("reputation", 0.0))
	var karma := float(stats.get("karma", 50.0))
	var age := GameState.age

	if term.begins_with("tag:"):
		return clampf(float(ActionLedger.tag_heat(term.substr(4))) / 3.0, 0.0, 1.5)
	if term.begins_with("world:"):
		return clampf(NpcWorld.get_world_tag_heat(term.substr(6)) / 8.0, 0.0, 1.5)

	match term:
		"health_low":
			return clampf((62.0 - health) / 62.0, 0.0, 1.5)
		"mood_low":
			return clampf((50.0 - mood) / 50.0, 0.0, 1.5)
		"wealth_low":
			return clampf((10.0 - wealth) / 60.0, 0.0, 1.5)
		"wealth_high":
			return clampf((wealth - 70.0) / 120.0, 0.0, 1.0)
		"reputation_low":
			return clampf((20.0 - reputation) / 20.0, 0.0, 1.2)
		"reputation_high":
			return clampf((reputation - 50.0) / 50.0, 0.0, 1.2)
		"karma_low":
			return clampf((45.0 - karma) / 45.0, 0.0, 1.2)
		"age_child":
			return 1.0 if age <= 12 else 0.0
		"age_teen":
			return 1.0 if age >= 13 and age <= 19 else 0.0
		"age_adult":
			return 1.0 if age >= 20 and age <= 45 else 0.0
		"age_mid":
			return 1.0 if age >= 46 and age <= 65 else 0.0
		"age_old":
			return 1.0 if age > 62 else 0.0
		"age_elder":
			return 1.0 if age > 78 else 0.0
		"npc_close":
			return clampf(float(_count_npc_by_relation("close")) / 10.0, 0.0, 1.5)
		"npc_enemy":
			return clampf(float(_count_npc_by_relation("enemy")) / 3.0, 0.0, 1.5)
		_:
			# 兜底：任何未识别的压力项都当作账本标签处理，
			# 这样事件核写 "善" / "情谊" / "家庭" 等标签都能直接影响权重。
			return clampf(float(ActionLedger.tag_heat(term)) / 3.0, 0.0, 1.5)
	return 0.0


func _count_npc_by_relation(kind: String) -> int:
	var count := 0
	for npc in NpcWorld.npcs.values():
		if not (npc is Dictionary):
			continue
		var opinion := int(npc.get("opinion", 0))
		var role := str(npc.get("role", ""))
		if kind == "close":
			if opinion >= 30 or role in ["家人", "挚友"]:
				count += 1
		elif kind == "enemy":
			if opinion <= -30 or role == "对手":
				count += 1
	return count


func _kernel_weight(kernel: Dictionary) -> float:
	var base := float(kernel.get("weight", 10.0))
	var multiplier := 1.0
	var pressures_value: Variant = kernel.get("pressures", {})
	if pressures_value is Dictionary:
		var pressures: Dictionary = pressures_value
		for term in pressures.keys():
			multiplier += _pressure(str(term)) * float(pressures[term])
	return base * maxf(0.2, multiplier)


func _global_stress() -> float:
	var stress := _pressure("health_low") \
		+ _pressure("mood_low") * 0.6 \
		+ _pressure("wealth_low") * 0.5 \
		+ _pressure("world:纷争") * 0.4
	return clampf(stress, 0.0, 2.0)


func _roll_severity() -> int:
	var stress := _global_stress()
	var heavy_chance := clampf(0.08 + stress * 0.16, 0.04, 0.5)
	var medium_chance := clampf(0.28 + stress * 0.10, 0.2, 0.55)
	var roll := _rng.randf()
	if roll < heavy_chance:
		return 3
	if roll < heavy_chance + medium_chance:
		return 2
	return 1


func _append_severity(description: String, severity: int) -> String:
	var suffix := str(SEVERITY_SUFFIX[clampi(severity - 1, 0, 2)])
	if suffix.is_empty():
		return description
	return description + "\n" + suffix


## 按概率把最近一次选择拼进叙述，让前后事件互相呼应。
## 例如："你忽然想起，前些年在「一场口角」里你选了「忍下来」。"
func _maybe_recall(description: String) -> String:
	if _rng.randf() > 0.28:
		return description
	var recent := ActionLedger.recent_choices(12)
	if recent.is_empty():
		return description
	var idx := _rng.randi_range(0, recent.size() - 1)
	var entry: Dictionary = recent[idx]
	var years_ago := maxi(1, GameState.age - int(entry.get("year", GameState.age)))
	var event_title := str(entry.get("event_title", "那件事"))
	var choice_text := str(entry.get("choice_text", ""))
	var prefixes := [
		"你忽然想起，%d 年前在「%s」里，你选了「%s」。",
		"这事让你想起 %d 年前的「%s」，那时你选了「%s」。",
		"不知怎么，你又记起 %d 年前的「%s」，你当时选了「%s」。"
	]
	var line: String = prefixes[_rng.randi_range(0, prefixes.size() - 1)] % [years_ago, event_title, choice_text]
	return description + "\n" + line


func _compose_context(kernel: Dictionary) -> Dictionary:
	var role := str(kernel.get("subject_role", ""))
	var npc := _pick_npc(role)
	var npc2 := _pick_npc("")
	var context := {
		"npc": str(npc.get("name", "邻居")),
		"npc_id": str(npc.get("id", "")),
		"npc_role": str(npc.get("role", "邻里")),
		"npc2": str(npc2.get("name", "熟人")),
		"place": _pick_from(PLACES),
		"thing": _pick_from(THINGS),
		"time": _pick_from(TIMES),
		"weather": _pick_from(WEATHERS),
		"money": _pick_from(MONEY_PHRASES)
	}

	# 危机核注入：凶器词（冰锥/房梁/板车……）让每次组合的死法都不一样。
	var raw_dangers: Variant = kernel.get("dangers", [])
	if raw_dangers is Array and not raw_dangers.is_empty():
		context["danger"] = _pick_from(raw_dangers)

	# 危机核注入：隐患句。有匹配隐患时引用其来源（几年前的那次选择），
	# 没有时用通用句——意外也可能毫无预兆。这是"化学反应"在叙事上的体现。
	var raw_htags: Variant = kernel.get("hazard_tags", [])
	if raw_htags is Array:
		context["hazard_line"] = _compose_hazard_line(raw_htags)

	return context


## 把玩家身上的匹配隐患写成一句叙事，嵌进危机事件的描述里。
func _compose_hazard_line(hazard_tags: Array) -> String:
	if _rng == null:
		reset_run()
	var matched := HazardLedger.get_matching(hazard_tags)
	if matched.is_empty():
		var generic := [
			"谁也说不准意外会从哪个角落钻出来。",
			"一切都和往常一样，看不出任何征兆。",
			"这样的日子你过了很多年，从没出过事。"
		]
		return str(generic[_rng.randi_range(0, generic.size() - 1)])

	var hazard: Dictionary = matched[_rng.randi_range(0, matched.size() - 1)]
	var years_ago := maxi(1, GameState.age - int(hazard.get("created_age", GameState.age)))
	var npc_id := str(hazard.get("npc_id", ""))
	if not npc_id.is_empty():
		var npc := NpcWorld.get_npc(npc_id)
		var npc_name := str(npc.get("name", "有人"))
		var grudge_lines := [
			"你想起%s看你的眼神，心里隐隐发沉。",
			"这些天你总觉得有人在暗处盯着你——像是%s。",
			"%s已经很久没和你说过话了，这比争吵更让人不安。"
		]
		return str(grudge_lines[_rng.randi_range(0, grudge_lines.size() - 1)]) % npc_name

	var hazard_name := str(hazard.get("name", "那个东西"))
	var source_event := str(hazard.get("source_event", "一件旧事"))
	var recall_lines := [
		"%s——%d 年前那场「%s」留下的东西，一直没有真正了结。",
		"你忽然想起%s，那是 %d 年前「%s」之后落下的。",
		"%s还在那里，像一句没有说完的话，已经跟了你 %d 年。"
	]
	var line: String = recall_lines[_rng.randi_range(0, recall_lines.size() - 1)]
	# 按占位符个数分流：两条是「名字+年数+来源」三参，一条是「名字+年数」两参。
	if line.count("%s") >= 2:
		return line % [hazard_name, years_ago, source_event]
	return line % [hazard_name, years_ago]


func _pick_npc(preferred_role: String = "") -> Dictionary:
	var all_npcs: Array = NpcWorld.npcs.values()
	if all_npcs.is_empty():
		return {"name": "邻居", "id": "", "role": "邻里", "opinion": 0}

	var role_matched: Array = []
	var related: Array = []
	for npc in all_npcs:
		if not (npc is Dictionary):
			continue
		var role := str(npc.get("role", ""))
		if not preferred_role.is_empty() and role == preferred_role:
			role_matched.append(npc)
		if role in ["家人", "挚友", "对手"] or int(npc.get("opinion", 0)) >= 20:
			related.append(npc)

	var pool: Array = role_matched if not role_matched.is_empty() else related
	if pool.is_empty():
		pool = all_npcs
	var picked: Dictionary = pool[_rng.randi_range(0, pool.size() - 1)]
	return picked


func _pick_from(items: Array) -> String:
	if items.is_empty():
		return ""
	return str(items[_rng.randi_range(0, items.size() - 1)])


func _pick_text(values: Variant, context: Dictionary, fallback: String) -> String:
	if not (values is Array) or values.is_empty():
		return fallback
	var list: Array = values
	var text := str(list[_rng.randi_range(0, list.size() - 1)])
	return _fill(text, context)


func _fill(text: String, context: Dictionary) -> String:
	var result := text
	for key in context.keys():
		result = result.replace("{%s}" % str(key), str(context[key]))
	return result


## 数值区间解析 + 严重度缩放：严重度越高，得失都更重。
func _resolve_effects(raw: Variant, severity: int) -> Dictionary:
	var resolved: Dictionary = {}
	if not (raw is Dictionary):
		return resolved
	var source: Dictionary = raw
	var factor := float(SEVERITY_FACTORS[clampi(severity - 1, 0, 2)])
	var mortality: Dictionary = ConfigService.get_value("mortality", {})
	var damage_multiplier := float(mortality.get("event_damage_multiplier", 1.0))
	for key in source.keys():
		var value: Variant = _resolve_number(source[key])
		if value is int or value is float:
			if str(key) == "lifespan_bonus":
				resolved[str(key)] = int(round(float(value) * 0.5))
			else:
				var scaled := int(round(float(value) * factor))
				# 硬核模式：负向健康效果额外放大，让"受伤/硬撑"真的有代价。
				if str(key) == "health" and scaled < 0:
					scaled = int(round(float(scaled) * damage_multiplier))
				resolved[str(key)] = scaled
		else:
			resolved[str(key)] = value
	return resolved


func _resolve_npc_effects(raw: Variant, context: Dictionary) -> Dictionary:
	if not (raw is Dictionary):
		return {}
	var source: Dictionary = raw
	var resolved: Dictionary = source.duplicate(true)

	var scope := str(resolved.get("scope", ""))
	if scope == "target":
		resolved["scope"] = str(context.get("npc_id", ""))
	elif scope == "target_role":
		resolved["scope"] = str(context.get("npc_role", "邻里"))

	for key in ["opinion_delta", "world_tag_heat"]:
		if resolved.has(key):
			resolved[key] = _resolve_number(resolved[key])
	return resolved


func _resolve_consequences(raw: Variant, context: Dictionary, severity: int) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if not (raw is Array):
		return result

	for item in raw:
		if not (item is Dictionary):
			continue
		var source: Dictionary = item
		var kind := str(source.get("kind", ""))
		if kind.is_empty():
			continue

		var delay := maxi(1, _resolve_number(source.get("delay", [2, 6])))
		var intensity := clampi(_resolve_number(source.get("intensity", [1, 2])) + severity - 1, 1, 3)
		var tags: Array = []
		var raw_tags: Variant = source.get("tags", [])
		if raw_tags is Array:
			for tag in raw_tags:
				tags.append(str(tag))

		result.append({
			"kind": kind,
			"delay_years": delay,
			"intensity": intensity,
			"chance": clampf(float(source.get("chance", 0.6)), 0.0, 1.0),
			"npc_id": str(context.get("npc_id", "")),
			"tags": tags
		})
	return result


func _resolve_number(value: Variant) -> int:
	if value is Array:
		var range_value: Array = value
		if range_value.size() >= 2:
			var low := int(range_value[0])
			var high := int(range_value[1])
			return _rng.randi_range(mini(low, high), maxi(low, high))
		return 0
	if value is float:
		return int(round(float(value)))
	if value is int:
		return int(value)
	return 0


func get_kernel_count() -> int:
	return KERNELS.size()


func get_peril_kernel_count() -> int:
	return PERIL_KERNELS.size()


func get_followup_kind_count() -> int:
	return FOLLOWUP_TEMPLATES.size()


func get_ripple_kind_count() -> int:
	return RIPPLE_TEMPLATES.size()
