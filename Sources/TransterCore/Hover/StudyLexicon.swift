import Foundation

/// Editorial additions. General meanings remain visible alongside specialised ones.
package enum StudyLexicon {
    private static let terms: [String: String] = [
        "algorithm": "算法", "complexity": "复杂度", "array": "数组", "list": "列表", "tuple": "元组",
        "queue": "队列", "stack": "栈", "heap": "堆", "hash": "散列", "pointer": "指针",
        "recursion": "递归", "iteration": "迭代", "compiler": "编译器", "interpreter": "解释器",
        "runtime": "运行时", "thread": "线程", "process": "进程", "concurrency": "并发",
        "parallelism": "并行性", "asynchronous": "异步的", "synchronous": "同步的", "callback": "回调",
        "closure": "闭包", "parameter": "参数", "argument": "实参", "variable": "变量",
        "constant": "常量", "function": "函数", "class": "类", "instance": "实例", "object": "对象",
        "interface": "接口", "protocol": "协议", "constructor": "构造函数", "inheritance": "继承",
        "polymorphism": "多态性", "exception": "异常", "repository": "代码仓库", "commit": "提交",
        "branch": "分支", "merge": "合并", "debug": "调试", "deployment": "部署", "plugin": "插件",
        "plug-in": "插件", "database": "数据库", "query": "查询", "schema": "模式", "cache": "缓存",
        "server": "服务器", "client": "客户端", "endpoint": "端点", "latency": "延迟", "bandwidth": "带宽",
        "dataset": "数据集", "preprocessing": "预处理", "feature": "特征", "label": "标签", "classifier": "分类器",
        "classification": "分类", "clustering": "聚类", "regression": "回归", "prediction": "预测",
        "inference": "推断", "overfitting": "过拟合", "overfit": "过拟合", "underfitting": "欠拟合",
        "underfit": "欠拟合", "regularization": "正则化", "regularisation": "正则化",
        "hyperparameter": "超参数", "hyperparameters": "超参数", "tokenizer": "分词器", "tokenization": "分词",
        "token": "词元", "embedding": "嵌入", "embeddings": "嵌入向量", "transformer": "Transformer 模型",
        "attention": "注意力", "encoder": "编码器", "decoder": "解码器", "prompt": "提示词",
        "gradient": "梯度", "backpropagation": "反向传播", "activation": "激活", "loss": "损失",
        "optimizer": "优化器", "optimization": "优化", "optimize": "优化", "epoch": "训练轮次",
        "batch": "批次", "dropout": "随机失活", "fine-tuning": "微调", "pretraining": "预训练",
        "logit": "对数几率", "logits": "未归一化的模型输出", "softmax": "归一化指数函数",
        "accuracy": "准确率", "precision": "精确率", "recall": "召回率", "validation": "验证",
        "vector": "向量", "scalar": "标量", "matrix": "矩阵", "tensor": "张量", "dimension": "维度",
        "derivative": "导数", "integral": "积分", "differentiation": "微分", "eigenvalue": "特征值",
        "eigenvector": "特征向量", "transpose": "转置", "norm": "范数", "determinant": "行列式",
        "logarithm": "对数", "exponential": "指数的", "equation": "方程", "probability": "概率",
        "distribution": "分布", "variance": "方差", "covariance": "协方差", "correlation": "相关性",
        "deviation": "偏差", "estimator": "估计量", "estimation": "估计", "median": "中位数",
        "mode": "众数", "quantile": "分位数", "percentile": "百分位数", "sample": "样本",
        "population": "总体", "sampling": "抽样", "likelihood": "似然", "bias": "偏差", "residual": "残差",
        "entropy": "熵", "randomness": "随机性", "significance": "显著性", "hypothesis": "假设",
        "significant": "显著的", "confounder": "混杂因素", "confounding": "混杂", "causality": "因果关系",
        "methodology": "研究方法论", "framework": "框架", "empirical": "实证的", "qualitative": "定性的",
        "quantitative": "定量的", "validity": "效度", "reliability": "信度", "reproducibility": "可复现性",
        "generalization": "泛化", "benchmark": "基准", "baseline": "基线", "ablation": "消融",
        "literature": "文献", "citation": "引文", "abstract": "摘要", "appendix": "附录", "peer": "同行"
    ]

    private static let names: [String: String] = [
        "Xcode": "苹果平台集成开发环境", "SwiftUI": "苹果的声明式界面框架",
        "AppKit": "macOS 应用界面框架", "UIKit": "iOS 应用界面框架",
        "macOS": "Mac 操作系统", "iOS": "iPhone 操作系统", "iPadOS": "iPad 操作系统",
        "iPhone": "苹果智能手机", "iPad": "苹果平板电脑", "MacBook": "苹果笔记本电脑",
        "Linux": "开源操作系统内核", "JavaScript": "JavaScript 编程语言",
        "TypeScript": "支持静态类型的 JavaScript 扩展语言", "SQLite": "嵌入式关系型数据库引擎",
        "IDE": "集成开发环境", "SDK": "软件开发工具包", "CLI": "命令行界面",
        "API": "应用程序编程接口", "APIs": "应用程序编程接口", "Git": "分布式版本控制系统",
        "GitHub": "代码托管平台", "SQL": "结构化查询语言", "HTTP": "超文本传输协议",
        "JSON": "JavaScript 对象表示法", "CPU": "中央处理器", "GPU": "图形处理器", "AI": "人工智能",
        "ML": "机器学习", "NLP": "自然语言处理", "LLM": "大语言模型", "OCR": "光学字符识别",
        "MSE": "均方误差", "RMSE": "均方根误差", "MAE": "平均绝对误差", "PCA": "主成分分析",
        "SVM": "支持向量机", "CNN": "卷积神经网络", "RNN": "循环神经网络", "SGD": "随机梯度下降"
    ]

    // These proper names also have ordinary meanings. Keep both, including the original IPA.
    private static let ambiguousNames: [String: String] = [
        "Swift": "Swift 编程语言", "Python": "Python 编程语言", "Java": "Java 编程语言",
        "Apple": "苹果公司", "Safari": "苹果网页浏览器", "Windows": "微软操作系统",
        "Rust": "Rust 编程语言", "Docker": "容器化平台"
    ]

    private static let basic: [String: [DictionarySense]] = [
        "train": [.init(.noun, "火车"), .init(.noun, "列车"), .init(.verb, "训练"), .init(.verb, "培养")],
        "good": [.init(.adjective, "好的"), .init(.adjective, "优良的"), .init(.noun, "好处")],
        "data": [.init(.noun, "数据"), .init(.noun, "资料")],
        "learning": [.init(.noun, "学习")],
        "mean": [.init(.verb, "意味着"), .init(.verb, "意思是"), .init(.noun, "平均数"), .init(.noun, "均值"),
                 .init(.adjective, "刻薄的"), .init(.adjective, "平均的")],
        "bank": [.init(.noun, "银行"), .init(.noun, "河岸"), .init(.verb, "把钱存入银行")],
        "run": [.init(.verb, "跑步"), .init(.verb, "运行"), .init(.verb, "经营"), .init(.verb, "执行"), .init(.noun, "奔跑")],
        "study": [.init(.noun, "研究"), .init(.noun, "学习"), .init(.verb, "学习"), .init(.verb, "研究")],
        "model": [.init(.noun, "模型"), .init(.noun, "模特"), .init(.verb, "建模")],
        "power": [.init(.noun, "力量"), .init(.noun, "功率"), .init(.term, "统计功效")],
        "take": [.init(.verb, "拿"), .init(.verb, "乘坐"), .init(.verb, "花费")],
        "embedding": [.init(.noun, "嵌入向量")],
        "account": [.init(.noun, "账户"), .init(.noun, "叙述")],
        "recall": [.init(.verb, "回忆"), .init(.verb, "召回")]
    ]

    private static let phrases: [String: String] = [
        "train a model": "训练模型", "train the model": "训练该模型", "take the train": "乘火车",
        "training data": "训练数据", "training set": "训练集", "test set": "测试集", "validation set": "验证集",
        "data set": "数据集", "sample mean": "样本均值", "mean squared error": "均方误差",
        "root mean squared error": "均方根误差", "mean absolute error": "平均绝对误差",
        "confidence interval": "置信区间", "standard error": "标准误", "standard deviation": "标准差",
        "null hypothesis": "原假设", "statistically significant": "具有统计学意义", "statistical power": "统计功效",
        "probability distribution": "概率分布", "random variable": "随机变量", "sample size": "样本量",
        "machine learning": "机器学习", "deep learning": "深度学习", "reinforcement learning": "强化学习",
        "supervised learning": "监督学习", "unsupervised learning": "无监督学习", "neural network": "神经网络",
        "large language model": "大语言模型", "natural language processing": "自然语言处理",
        "gradient descent": "梯度下降", "learning rate": "学习率", "loss function": "损失函数",
        "precision and recall": "精确率与召回率", "false positive": "假阳性", "false negative": "假阴性",
        "research question": "研究问题", "literature review": "文献综述", "peer review": "同行评审",
        "case study": "案例研究", "source code": "源代码", "version control": "版本控制",
        "bank account": "银行账户", "river bank": "河岸", "power supply": "电源",
        "run a business": "经营企业", "run the program": "运行程序",
        "take into account": "考虑到", "look forward to": "期待", "look up": "查阅",
        "in terms of": "就…而言", "as a result": "因此", "carry out": "执行", "deal with": "处理"
    ]

    private static let examples: [String: BilingualText] = [
        "train": .init("We trained the model on a large dataset.", "我们用一个大型数据集训练了模型。"),
        "mean": .init("The sample mean is twelve.", "样本均值为十二。"),
        "bank": .init("They sat on the river bank.", "他们坐在河岸上。"),
        "run": .init("Run the tests before each release.", "每次发布前都要运行测试。"),
        "study": .init("The study included two groups.", "这项研究包括两组。"),
        "take into account": .init("We took the delay into account.", "我们考虑到了延误。"),
        "model": .init("The model predicts daily demand.", "该模型预测每日需求。"),
        "sample": .init("We drew a random sample.", "我们抽取了一个随机样本。"),
        "confidence interval": .init("The confidence interval is wide.", "置信区间很宽。"),
        "covariance": .init("The covariance is positive.", "协方差为正。"),
        "regularization": .init("We added regularization to the model.", "我们在模型中加入了正则化。"),
        "overfitting": .init("Early stopping can help prevent overfitting.", "提前停止训练有助于防止过拟合。"),
        "tokenizer": .init("This tokenizer splits text into tokens.", "这个分词器把文本拆分成词元。"),
        "embedding": .init("Each word has an embedding.", "每个词都有一个嵌入向量。"),
        "hyperparameter": .init("The learning rate is a hyperparameter.", "学习率是一个超参数。"),
        "recall": .init("The new classifier improved recall.", "新分类器提高了召回率。"),
        "api": .init("The API returns a list of results.", "该接口会返回一组结果。"),
        "git": .init("Our team uses Git to track changes.", "我们团队用 Git 跟踪改动。")
    ]

    package static func name(_ word: String) -> String? { names[word] ?? ambiguousNames[word] }
    package static func isExclusiveName(_ word: String) -> Bool { names[word] != nil }
    package static func phrase(_ text: String) -> String? { phrases[text] }

    package static func seed(_ word: String, lemma: String?) -> DictionaryEntry {
        var entry = DictionaryEntry(word: word)
        entry.lemma = lemma
        let key = (lemma ?? word).lowercased()
        if let name = name(word) { entry.add(.term, name) }
        if let term = terms[word.lowercased()] ?? terms[key] { entry.add(.term, term) }
        for sense in basic[word.lowercased()] ?? [] { entry.add(sense.part, sense.meaning) }
        if let phrase = phrases[key] { entry.add(.phrase, phrase) }
        if let example = examples[key], key != "git" && key != "api" || names[word] != nil { entry.examples = [example] }
        let related = phrases.keys.filter { $0.split(separator: " ").contains(Substring(key)) }.sorted()
        entry.phrases = related.prefix(3).compactMap { phrase in phrases[phrase].map { .init(phrase, $0) } }
        return entry
    }

    /// A POS estimate can reorder groups but is not evidence for a particular meaning.
    package static func rank(_ entry: inout DictionaryEntry, context: WordContext?, part: PartOfSpeech?) {
        guard let context, !context.before.isEmpty || !context.after.isEmpty else { return }
        let key = (entry.lemma ?? entry.word).lowercased()
        let left = context.before.suffix(3).map { $0.lowercased() }
        let right = context.after.prefix(3).map { $0.lowercased() }
        let words = Set(left + right)
        func has(_ markers: String...) -> Bool { !words.isDisjoint(with: markers) }
        let preferred: String?
        switch key {
        case "mean" where has("sample", "squared", "arithmetic", "geometric", "population", "absolute", "variance"): preferred = "均值"
        case "mean" where has("what", "does", "do", "did", "you", "that"): preferred = "意思是"
        case "mean" where has("being", "cruel"): preferred = "刻薄的"
        case "train" where has("model", "network", "classifier", "data", "algorithm", "models"): preferred = "训练"
        case "train" where has("railway", "station", "platform", "ticket", "catch", "take", "board"): preferred = "火车"
        case "bank" where has("river", "stream", "lake"): preferred = "河岸"
        case "bank" where has("account", "loan", "credit", "financial", "deposit"): preferred = "银行"
        case "run" where has("program", "tests", "code", "script", "app", "command", "server"): preferred = "运行"
        case "run" where has("company", "business", "shop"): preferred = "经营"
        case "recall" where has("precision", "classifier", "metric", "accuracy"): preferred = "召回率"
        case "power" where has("statistical", "hypothesis"): preferred = "统计功效"
        case "model" where has("trained", "train", "language", "predictive", "statistical"): preferred = "模型"
        default:
            preferred = has("data", "statistical", "training", "model", "code", "computer", "function", "software")
                ? terms[key] : nil
        }
        if let preferred, let index = entry.senses.firstIndex(where: { $0.meaning == preferred }) {
            entry.recommended = preferred
            let sense = entry.senses.remove(at: index)
            entry.senses.insert(sense, at: 0)
        } else if let part, part != .other, entry.senses.first?.part != .term {
            entry.senses = entry.senses.filter { $0.part == part } + entry.senses.filter { $0.part != part }
        }
        if let phrase = entry.matchedPhrase {
            entry.phrases.removeAll { $0.english == phrase.english }
            if let example = examples[phrase.english] { entry.examples.insert(example, at: 0) }
        }
    }
}
