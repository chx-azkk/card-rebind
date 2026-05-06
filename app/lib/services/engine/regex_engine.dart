import '../../models/sms_model.dart';

/// 正则引擎 - 基于签名提取和关键词匹配
class RegexEngine {
  /// 平台别名映射表（可从远程更新）
  final Map<String, String> aliasMap;

  /// 正则规则列表
  final List<RegexRule> rules;

  /// 触发关键词列表
  final List<String> keywords;

  RegexEngine({
    Map<String, String>? aliasMap,
    List<RegexRule>? rules,
    List<String>? keywords,
  })  : aliasMap = aliasMap ?? _defaultAliasMap,
        rules = rules ?? _defaultRules,
        keywords = keywords ?? _defaultKeywords;

  /// 识别短信
  IdentifyResult identify(SmsMessage sms) {
    final content = sms.content;

    // 1. 提取签名 【xxx】
    final sigMatch = RegExp(r'【(.+?)】').firstMatch(content);
    if (sigMatch == null) {
      // 无签名，正则引擎无法处理
      return IdentifyResult(
        platformName: null,
        isBindAction: false,
        confidence: 0,
        reason: '无签名头，正则引擎无法识别',
        needsConfirm: true,
      );
    }

    final signature = sigMatch.group(1)!;

    // 2. 检查是否包含验证码关键词
    bool hasKeyword = keywords.any((kw) => content.contains(kw));
    if (!hasKeyword) {
      return IdentifyResult(
        platformName: null,
        isBindAction: false,
        confidence: 0,
        reason: '不含验证码关键词，非绑定行为',
      );
    }

    // 3. 签名映射 - 先查直接别名
    String? platformName = aliasMap[signature];

    // 4. 没有直接匹配，遍历正则规则
    if (platformName == null) {
      for (final rule in rules) {
        if (RegExp(rule.signaturePattern, caseSensitive: false)
            .hasMatch(signature)) {
          platformName = rule.platformName;
          break;
        }
      }
    }

    // 5. 都没匹配到，用原始签名作为平台名
    final bool needsConfirm = platformName == null;
    platformName ??= signature;

    return IdentifyResult(
      platformName: platformName,
      isBindAction: true,
      confidence: needsConfirm ? 0.5 : 1.0,
      reason: needsConfirm
          ? '签名 "$signature" 未在映射表中，标记待确认'
          : '签名匹配: $signature → $platformName',
      needsConfirm: needsConfirm,
    );
  }

  /// 默认别名映射
  static const Map<String, String> _defaultAliasMap = {
    '京东': '京东',
    'JD': '京东',
    '京东商城': '京东',
    '淘宝': '淘宝',
    'Taobao': '淘宝',
    '天猫': '天猫',
    'Tmall': '天猫',
    '支付宝': '支付宝',
    'Alipay': '支付宝',
    '微信': '微信',
    'WeChat': '微信',
    '微信支付': '微信支付',
    '美团': '美团',
    'Meituan': '美团',
    '美团外卖': '美团外卖',
    '饿了么': '饿了么',
    'eleme': '饿了么',
    '抖音': '抖音',
    'Douyin': '抖音',
    'TikTok': '抖音',
    '快手': '快手',
    'Kuaishou': '快手',
    '微博': '微博',
    'Weibo': '微博',
    'QQ': 'QQ',
    '腾讯': '腾讯',
    'Tencent': '腾讯',
    'QQ邮箱': 'QQ邮箱',
    '网易': '网易',
    'NetEase': '网易',
    '网易云音乐': '网易云音乐',
    '哔哩哔哩': '哔哩哔哩',
    'B站': '哔哩哔哩',
    'Bilibili': '哔哩哔哩',
    '拼多多': '拼多多',
    'PDD': '拼多多',
    '小红书': '小红书',
    'RED': '小红书',
    '知乎': '知乎',
    'Zhihu': '知乎',
    '豆瓣': '豆瓣',
    'Douban': '豆瓣',
    '滴滴': '滴滴',
    'DiDi': '滴滴',
    '滴滴出行': '滴滴出行',
    '高德': '高德地图',
    '高德地图': '高德地图',
    '百度': '百度',
    'Baidu': '百度',
    '百度网盘': '百度网盘',
    '百度地图': '百度地图',
    '中国银行': '中国银行',
    '工商银行': '工商银行',
    '建设银行': '建设银行',
    '农业银行': '农业银行',
    '招商银行': '招商银行',
    '交通银行': '交通银行',
    '邮储银行': '邮储银行',
    '中信银行': '中信银行',
    '平安银行': '平安银行',
    '光大银行': '光大银行',
    '12306': '12306',
    '铁路': '12306',
    '携程': '携程',
    'Ctrip': '携程',
    '去哪儿': '去哪儿',
    'Qunar': '去哪儿',
    '飞猪': '飞猪',
    'Apple': 'Apple',
    '苹果': 'Apple',
    'GitHub': 'GitHub',
    '阿里云': '阿里云',
    'AlibabaCloud': '阿里云',
    '华为': '华为',
    'Huawei': '华为',
    '小米': '小米',
    'Xiaomi': '小米',
    '中国电信': '中国电信',
    '中国联通': '中国联通',
    '中国移动': '中国移动',
    '顺丰': '顺丰速运',
    'SF': '顺丰速运',
    '中通': '中通快递',
    '韵达': '韵达快递',
    '圆通': '圆通快递',
    '申通': '申通快递',
  };

  /// 默认正则规则
  static const List<RegexRule> _defaultRules = [
    RegexRule(
      signaturePattern: r'京东|JD|jd',
      platformName: '京东',
    ),
    RegexRule(
      signaturePattern: r'淘宝|taobao|TaoBao',
      platformName: '淘宝',
    ),
    RegexRule(
      signaturePattern: r'天猫|tmall|Tmall',
      platformName: '天猫',
    ),
    RegexRule(
      signaturePattern: r'支付宝|alipay|Alipay',
      platformName: '支付宝',
    ),
    RegexRule(
      signaturePattern: r'微信|wechat|WeChat',
      platformName: '微信',
    ),
    RegexRule(
      signaturePattern: r'美团|meituan|Meituan',
      platformName: '美团',
    ),
    RegexRule(
      signaturePattern: r'抖音|douyin|Douyin|tiktok|TikTok',
      platformName: '抖音',
    ),
    RegexRule(
      signaturePattern: r'哔哩哔哩|bilibili|Bilibili|B站',
      platformName: '哔哩哔哩',
    ),
    RegexRule(
      signaturePattern: r'拼多多|pdd|PDD',
      platformName: '拼多多',
    ),
  ];

  /// 默认关键词
  static const List<String> _defaultKeywords = [
    '验证码',
    '校验码',
    '动态码',
    '安全码',
    '确认码',
    '登录码',
  ];
}

/// 正则规则
class RegexRule {
  final String signaturePattern;
  final String platformName;
  final String keyword;
  final int priority;
  final bool enabled;

  const RegexRule({
    required this.signaturePattern,
    required this.platformName,
    this.keyword = '验证码',
    this.priority = 0,
    this.enabled = true,
  });
}
