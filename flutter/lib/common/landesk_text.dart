import 'package:flutter/widgets.dart';

const _chinese = <String, String>{
  'Checking for updates…': '正在检查更新…',
  'Downloading and verifying…': '正在下载并校验…',
  'No newer signed release found': '当前渠道暂无已签名的新版本',
  'Install the app and service in the same directory first': '请先将桌面程序与系统服务安装到同一目录，再更新',
  'Ready to install': '下载完成，可以安装',
  'Update available': '发现新版本',
  'Waiting for an idle session': '远控会话进行中或无法确认空闲，请稍后重试',
  'Administrator approval required': '请点击更新并重启，在本机授权安装',
  'Verifying package…': '正在校验安装包…',
  'Cannot verify the update feed': '无法获取或验证更新清单',
  'Update failed or was cancelled': '更新失败或已取消',
  'Stable releases': '正式版',
  'Preview releases': '预览版',
  'Check GitHub for updates automatically': '自动从 GitHub 检查更新',
  'Download updates in the background': '后台下载更新',
  'Install and restart when idle': '无远控会话时自动安装并重启应用',
  'Check for updates': '检查更新',
  'Download update': '下载更新',
  'Update and restart': '更新并重启',
  'About LanDesk': '关于 LanDesk',
  'Settings protected during remote access': '远控连接期间，设置已受保护',
  'Disconnect the remote session, then unlock Security settings on this computer to change the password. Settings become available automatically after disconnection.': '当前有远控连接，且未允许远端修改配置。请先断开连接，再在这台电脑上解锁安全设置、更改密码。连接断开后，设置会自动恢复操作。',
  'Back to home': '返回首页',
  'Private network': '私有网络',
  'Connect with a LAN or Tailscale IP address. Passwords and host approval still apply.':
      '通过局域网或 Tailscale IP 地址连接，仍需密码验证或被控端批准。',
  'Native connections use unencrypted transport. Use Tailscale or a VPN for encrypted transport.':
      '原生直连不加密传输。需要加密时，请搭配 Tailscale 或 VPN 使用。',
  'Direct connection port': '直连端口',
  'Use a port between 1 and 65535': '请填写 1–65535 之间的端口',
  'Change IP address': '修改 IP 地址',
  'Use the new address of the same computer': '请输入同一台电脑的新地址',
  'Enter a private IP address': '请输入有效的内网 IP 地址',
  'Disconnect before changing the IP address': '请先断开连接，再修改 IP 地址',
  'This address is already saved': '此地址已有保存的电脑',
  'Could not move the saved computer': '修改已保存电脑的地址失败',
  'Apply': '应用',
  'Starting': '正在启动',
  'starting': '正在启动',
  'listening': '已就绪',
  'disabled': '未开启',
  'error': '启动失败',
  'Virtual keys': '虚拟按键',
  'Edit layout': '编辑布局',
  'All windows': '窗口概览',
  'Show desktop': '返回桌面',
  'Connection guide': '连接指南',
  'Could not open the setup guide': '无法打开连接指南',
};

String landeskText(BuildContext context, String text) {
  final locale = Localizations.maybeLocaleOf(context);
  if (locale?.languageCode == 'zh') return _chinese[text] ?? text;
  return text;
}
