'use strict';
const $ = selector => document.querySelector(selector);
function el(tag, text, cls) {
  const node = document.createElement(tag);
  if (text != null) node.textContent = text;
  if (cls) node.className = cls;
  return node;
}
function utc(ms) {
  return new Date(Number(ms)).toISOString().slice(0, 19).replace('T', ' ') + ' UTC';
}
async function read(path) {
  const response = await fetch(path);
  if (!response.ok) throw Error(path);
  return response.json();
}
function retry(box, message, action) {
  const button = el('button', '重试');
  button.onclick = action;
  box.replaceChildren(message, button);
}
async function load(box, start) {
  if (location.protocol === 'file:') {
    box.textContent = '请通过 HTTP 静态服务器打开网站。';
    return;
  }
  box.textContent = '正在加载报告…';
  try {
    await start();
  } catch (error) {
    console.error(error);
    retry(box, '数据加载失败，请检查文件及格式。', () => location.reload());
  }
}
const categories = ['passed','failed','resources','unsupported_backend','environment_error','no_tests','skipped','unknown'];
function distribution(bar, counts) {
  for (const key of categories) {
    if (!counts[key]) continue;
    const segment = el('i', null, key);
    segment.style.flexGrow = counts[key];
    bar.append(segment);
  }
}
const labels = {
  "passed": "通过",
  "failed": "失败",
  "fetch": "获取",
  "resolve": "解析",
  "workspace": "工作区",
  "workspace_error": "工作区准备失败",
  "dependencies": "依赖",
  "resolution_error": "版本解析失败",
  "install": "安装",
  "acquire": "获取或安装",
  "fetch_error": "获取失败",
  "dependency_error": "依赖解析失败",
  "install_error": "安装失败",
  "acquire_error": "获取或安装失败",
  "compile_error": "编译失败",
  "test_failure": "测试失败",
  "test_compile_error": "测试编译失败",
  "execution_error": "执行异常",
  "target_timeout": "单包超时",
  "target_disk_limit": "单包空间超限",
  "run_timeout": "整批超时",
  "run_disk_limit": "整批空间超限",
  "resources": "资源限制",
  "timeout": "超时",
  "unsupported_backend": "后端不支持",
  "environment_error": "环境异常",
  "build_error": "构建异常",
  "no_tests": "无测试",
  "skipped": "全部跳过",
  "not_run": "未运行",
  "compiler_diagnostic": "编译器报错",
  "command_failed": "命令执行失败",
  "unsupported_manifest": "模块清单不兼容",
  "manifest_error": "模块清单加载失败",
  "missing_tool": "缺少工具",
  "unsupported_tool": "工具或版本不受支持",
  "missing_input": "缺少输入文件",
  "prebuild_error": "预构建失败",
  "plan": "构建规划",
  "tools": "工具准备",
  "extract": "解压安装",
  "compile": "源码编译",
  "link": "链接",
  "execute": "测试执行",
  "collect": "结果收集",
  "invalid_summary": "无有效测试摘要",
  "test_prebuild": "测试预构建",
  "test_compile": "测试编译",
  "prebuild": "预构建",
  "build": "编译",
  "test": "测试",
  "unknown": "未判定",
  "community": "真实模块",
  "synthetic": "合成",
  "unverified": "未验证"
};
function label(key) { return Object.hasOwn(labels, key) ? labels[key] : labels.unknown; }
