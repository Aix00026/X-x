# X-x 修图软件 1.0

全中文 iOS 修图软件（SwiftUI，最低 iOS 17，iOS 26 自动液态玻璃底栏/控件）。

## 五页
修图 / 历史 / AI助手 / 素材 / 我的

## 真功能（本地，不耗额度）
- 导入照片、42 个自调滤镜（CoreImage 参数预设，中文名，缩略图预览）
- 调节：亮度/对比度/饱和度/曝光/色温/锐化/暗角
- 裁剪（比例）、旋转、翻转、撤销
- 文字、贴纸（可拖动、长按删除）、涂鸦、马赛克涂抹
- 拼图（2-4 张）
- 保存到相册 + 历史页存图、点开接着改、长按删除
- AI助手本地指令：说「加个胶片滤镜」等滤镜名直接本地修
- 系统通知权限 + AI 完成通知、全界面触感反馈

## AI 接口（占位待接后台）
消除/去人物/换背景/扩图与助手对话修图走自有后台：
- 「我的」里填接口地址（密钥只放后台，手机不存密钥）
- 协议：POST {地址}/edit，JSON {action, prompt, image_base64}，请求头 X-Device-ID
- 返回：{image_base64, message}
- 后台计划：Cloudflare Workers AI 免费额度打底，高清切 Seedream

## 素材
当前为系统表情/系统字体/自制渐变；后续接入免费授权素材库。

## 构建
GitHub Actions（.github/workflows/build-unsigned.yml）出未签名 IPA，签名后安装。
Bundle ID：com.aix.x-x

构建说明：SDKROOT=iphoneos，GitHub Actions 未签名编译。
重新触发构建：排队未分到机器。
再次重新触发构建。
重新触发构建。
重新触发构建。
