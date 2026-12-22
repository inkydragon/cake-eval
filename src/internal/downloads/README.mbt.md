# Mooncakes 下载榜

近七天榜单读取 [`popular[].trends`](https://github.com/moonbitlang/mooncakes.io/blob/main/src/page/home/home_page.mbt)，
累计榜单读取 [`search[].downloads`](https://github.com/moonbitlang/mooncakes.io/blob/main/src/page/search/server_search.mbt)。
下载量属于 Module，不能解释为某个版本的下载量。全量请求用注册表统计值确定请求条数，接口返回的榜单可能更短。
不推断缺失模块的下载量。

[排名校验](ranking.mbt)拒绝重复模块、无效计数和逆序，保留并列顺序。CSV 保留所有返回行。
JSON 依次排除已撤回、测试模块和未通过[名单解析器](../plan/plan.mbt)校验的条目，每项只计一次。
没有可评测模块时保留 CSV，命令返回失败并保持原 JSON 文件不变。
