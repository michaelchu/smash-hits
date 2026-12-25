extends RefCounted

# Stable order within each division. Country, men, women.
const COUNTRIES := {
	"CHN":
	[
		"China",
		[
			"Liang Zeyu",
			"Sun Haoran",
			"Zhou Yichen",
			"Guo Minghao",
			"Wang Junjie",
			"Chen Zihan",
			"Wu Tianyu",
			"Liu Bowen",
			"Zhang Rui",
			"Xu Jiahao",
			"Lin Yuxuan",
			"He Zhiwei",
			"Tang Kai",
			"Feng Yiming"
		],
		[
			"Liu Xinyi",
			"Chen Yutong",
			"Wang Jingyi",
			"Li Ruoxi",
			"Guo Shihan",
			"Zhou Mengyao",
			"Wu Yuxin",
			"Sun Jiaqi",
			"Zhao Yiran",
			"Tang Xiaoyu",
			"Xu Wenjing",
			"He Kexin",
			"Lin Yue",
			"Fang Siyu"
		]
	],
	"INA":
	[
		"Indonesia",
		[
			"Ardi Pratama",
			"Dimas Saputra",
			"Bagas Nugraha",
			"Fajar Wibowo",
			"Ilham Permana",
			"Rizky Santoso",
			"Andika Putra",
			"Bayu Kurniawan",
			"Hendra Wijaya",
			"Rangga Setiawan",
			"Surya Aditya",
			"Gunawan"
		],
		[
			"Ayu Lestari",
			"Putri Wulandari",
			"Dewi Amalia",
			"Citra Maharani",
			"Sari Handayani",
			"Nadia Permata",
			"Intan Puspita",
			"Ratna Kusuma",
			"Fitri Anggraini",
			"Melati Utami",
			"Rani Safitri",
			"Sulastri"
		]
	],
	"JPN":
	[
		"Japan",
		[
			"Haruto Nishimura",
			"Ren Mizuno",
			"Kaito Mori",
			"Sota Arai",
			"Yuto Sugiyama",
			"Riku Hasegawa",
			"Takumi Kondo",
			"Daiki Ueda",
			"Koki Sakamoto",
			"Naoki Endo"
		],
		[
			"Yui Kawaguchi",
			"Aoi Ishida",
			"Mei Okada",
			"Hana Nakano",
			"Rina Takeda",
			"Akari Ono",
			"Mio Shimizu",
			"Ayaka Maeda",
			"Nanami Ito",
			"Saki Fujita"
		]
	],
	"DEN":
	[
		"Denmark",
		[
			"Mikkel Sørensen",
			"Emil Kjær",
			"Anders Møller",
			"Jonas Dahl",
			"Lucas Thomsen",
			"Frederik Lund",
			"Magnus Holm",
			"Oliver Vestergaard",
			"Rasmus Bjerre"
		],
		[
			"Freja Larsen",
			"Sofie Nielsen",
			"Ida Jørgensen",
			"Alma Kristensen",
			"Clara Poulsen",
			"Emma Bruun",
			"Mathilde Bach",
			"Laura Nygaard",
			"Julie Lind"
		]
	],
	"MAS":
	[
		"Malaysia",
		[
			"Lim Wei Sheng",
			"Tan Jun Hao",
			"Amir Hakim",
			"Arif Zulkifli",
			"Ng Kai Wen",
			"Lee Zhi Yang",
			"Kavin Raj",
			"Chong Jian Ming",
			"Farid Azman"
		],
		[
			"Goh Xin Yi",
			"Nur Aisyah",
			"Wong Pei Ling",
			"Siti Farhana",
			"Teh Jia Min",
			"Kavitha Devi",
			"Chua Mei Qi",
			"Fatin Izzati",
			"Yap Hui Wen"
		]
	],
	"IND":
	[
		"India",
		[
			"Arjun Menon",
			"Rohan Kulkarni",
			"Aditya Nair",
			"Vivek Rao",
			"Karthik Iyer",
			"Aman Verma",
			"Siddharth Das",
			"Gurpreet Singh"
		],
		[
			"Ananya Pillai",
			"Aditi Sharma",
			"Nisha Patel",
			"Meera Reddy",
			"Kavya Rao",
			"Simran Kaur",
			"Diya Bose",
			"Shreya Joshi"
		]
	],
	"KOR":
	[
		"South Korea",
		[
			"Kang Min-jun",
			"Kim Ji-ho",
			"Lee Hyun-woo",
			"Park Do-yun",
			"Choi Jun-seo",
			"Yoon Tae-min",
			"Han Seung-ho",
			"Seo Jin-woo"
		],
		[
			"Kim Seo-yeon",
			"Lee Ha-eun",
			"Park Ji-yu",
			"Jeong Su-bin",
			"Choi Ye-rin",
			"Oh Min-ji",
			"Lim Na-yeon",
			"Kwon Da-in"
		]
	],
	"TPE":
	[
		"Chinese Taipei",
		[
			"Lin Yu-cheng",
			"Chen Po-han",
			"Huang Wei-ting",
			"Tsai Chih-hao",
			"Wu Kuan-yu",
			"Hsu Cheng-en",
			"Chang Chia-wei"
		],
		[
			"Chen Yu-ting",
			"Lin Hsin-yi",
			"Wang Chia-ling",
			"Huang Yi-hsuan",
			"Tsai Pei-jung",
			"Chou Tzu-han",
			"Yang Chia-yu"
		]
	],
	"THA":
	[
		"Thailand",
		[
			"Nattapong Srisuk",
			"Kittipong Saengchai",
			"Phurin Wongsawat",
			"Anan Chaiyasit",
			"Thanawat Sukjai",
			"Krit Phromdee"
		],
		[
			"Pimchanok Suksai",
			"Nattaya Boonmee",
			"Kanya Srisawat",
			"Arisa Thongchai",
			"Supansa Charoen",
			"Malinee Wongsa"
		]
	],
	"FRA":
	[
		"France",
		["Lucas Moreau", "Théo Garnier", "Antoine Perrin", "Mathis Laurent", "Noé Faure"],
		["Léa Bernard", "Chloé Marchand", "Inès Roux", "Manon Petit", "Zoé Lefèvre"]
	],
	"SGP":
	[
		"Singapore",
		["Tan Jun Kai", "Ong Wei Jie", "Marcus Koh", "Hafiz Rahman"],
		["Cheryl Lim", "Teo Shi Min", "Amanda Yeo", "Nur Iman"]
	],
	"CAN":
	[
		"Canada",
		["Nathan Campbell", "Alexandre Gagnon", "Ethan Wong"],
		["Emily Fraser", "Audrey Tremblay", "Olivia Chen"]
	],
	"ENG":
	[
		"England",
		["Oliver Bennett", "Isaac Ward", "James Patel"],
		["Amelia Hughes", "Grace Walker", "Asha Shah"]
	],
	"ESP":
	[
		"Spain",
		["Alejandro Ruiz", "Pablo Navarro", "Diego Martín"],
		["Lucía Serrano", "Inés García", "Alba Molina"]
	],
	"GER":
	[
		"Germany",
		["Felix Schäfer", "Jan Becker", "Lukas Wagner"],
		["Lena Fischer", "Anna Hoffmann", "Leonie Weber"]
	],
	"NED": ["Netherlands", ["Daan de Vries", "Bram Visser"], ["Sanne van Dijk", "Lotte Bakker"]],
	"FIN": ["Finland", ["Eero Laine"], ["Aino Niemi"]],
	"SWE": ["Sweden", ["Erik Lindström"], ["Elin Berg"]],
	"POL": ["Poland", ["Jakub Nowak"], ["Zofia Kowalska"]],
	"CZE": ["Czechia", ["Jan Dvořák"], ["Tereza Nováková"]],
	"ITA": ["Italy", ["Luca Ferri"], ["Giulia Conti"]],
	"POR": ["Portugal", ["Tiago Costa"], ["Inês Almeida"]],
	"USA": ["United States", ["Evan Brooks", "Daniel Nguyen"], ["Maya Reed", "Ava Park"]],
	"BRA": ["Brazil", ["Rafael Mendes", "Caio Rocha"], ["Beatriz Silva", "Luana Santos"]],
	"MEX": ["Mexico", ["Mateo Herrera"], ["Valeria Cruz"]],
	"AUS": ["Australia", ["Liam Walsh", "Jayden Tran"], ["Ruby Wilson", "Isla Nguyen"]],
	"NZL": ["New Zealand", ["Finn Taylor"], ["Maia Harris"]],
	"EGY": ["Egypt", ["Omar Hassan"], ["Salma Adel"]],
	"NGR": ["Nigeria", ["Chidi Okafor"], ["Amaka Obi"]],
	"RSA": ["South Africa", ["Sipho Dlamini"], ["Lerato Mokoena"]],
	"VIE": ["Vietnam", ["Nguyễn Minh Quân", "Trần Đức Anh"], ["Lê Thu Hà", "Phạm Ngọc Mai"]],
	"PHI": ["Philippines", ["Miguel Reyes"], ["Bianca Flores"]],
	"SRI": ["Sri Lanka", ["Kasun Perera"], ["Dinithi Fernando"]],
	"BEL": ["Belgium", ["Louis Dubois"], ["Noor Janssens"]]
}
