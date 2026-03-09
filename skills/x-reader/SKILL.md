# x-reader Skill

Universal content reader — fetch, transcribe, and digest content from any platform.

## When to Use This Skill

Use this skill when:
- User asks to read/summarize/extract content from a URL
- User wants to fetch an article, video, or any web content
- User shares a YouTube/Bilibili/WeChat/XiaoHongShu/Twitter/RSS link and wants the content
- User wants to check their x-reader inbox

## Setup

The x-reader is already installed in a Python virtual environment at `~/x-reader/`.

```bash
# Activate the venv
source ~/x-reader/.venv/bin/activate
```

## Available Commands

### 1. Read a Single URL
```bash
x-reader <url>
```

Examples:
- YouTube: `x-reader https://www.youtube.com/watch?v=xxx`
- Bilibili: `x-reader https://www.bilibili.com/video/BVxxx`
- WeChat (微信公众号): `x-reader https://mp.weixin.qq.com/s/xxx`
- Twitter/X: `x-reader https://x.com/user/status/xxx`
- XiaoHongShu (小红书): `x-reader https://www.xiaohongshu.com/explore/xxx`
- RSS: `x-reader https://example.com/feed.xml`
- Any webpage: `x-reader https://example.com/article`

### 2. Read Multiple URLs
```bash
x-reader <url1> <url2> <url3>
```

### 3. List Inbox
```bash
x-reader list
```

### 4. Clear Inbox
```bash
x-reader clear
```

### 5. Login to Platform (for browser fallback)
```bash
x-reader login xhs    # Login to XiaoHongShu
x-reader login wechat # Login to WeChat
```

## Platform Support

| Platform | Text Fetch | Video/Audio |
|----------|-----------|-------------|
| YouTube | ✅ | ✅ (subtitles) |
| Bilibili | ✅ | ✅ |
| Twitter/X | ✅ | - |
| WeChat (微信公众号) | ✅ | - |
| XiaoHongShu (小红书) | ✅ | - |
| RSS | ✅ | - |
| Telegram | ✅ | - |
| Any webpage | ✅ | - |

## Supported Content Types

- **Articles**: News, blog posts, WeChat articles
- **Videos**: YouTube, Bilibili (with subtitles)
- **Social Posts**: Twitter, XiaoHongShu, WeChat
- **RSS Feeds**: Any RSS/Atom feed
- **Telegram Messages**: Channel posts

## Workflow

1. When user provides a URL, use `x-reader <url>` to fetch content
2. For video content, x-reader will get metadata + subtitles if available
3. Results are saved to inbox automatically
4. Summarize the content for the user

## Notes

- No API keys needed for basic text fetching
- For video transcription, Groq API key can be added later
- Browser fallback (Playwright) is available for anti-scraping sites

## Example Usage

User: "Can you read this article?"
User shares: https://mp.weixin.qq.com/s/abc123

Action:
```bash
source ~/x-reader/.venv/bin/activate
x-reader https://mp.weixin.qq.com/s/abc123
```

Then summarize the content for the user.
