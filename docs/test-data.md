# Local test data

This dataset is for local development only. Never create these accounts in production.

## Accounts

All accounts use the password `HereTest123!`.

| Email | Nickname | Purpose |
| --- | --- | --- |
| `ios-test@here.local` | Here测试员 | Primary iOS account with province-level footprints |
| `traveler.chen@here.local` | 陈小路 | Public travel posts and mutual follow |
| `sichuan.girl@here.local` | 川川 | Public travel posts and mutual follow |
| `coast.ning@here.local` | 阿宁看海 | Public travel posts and mutual follow |
| `north.zhou@here.local` | 北方小周 | Public travel posts and follower-only relationship |
| `hangzhou.mumu@here.local` | 木木在杭州 | Hangzhou memories and threaded replies |
| `xian.ayan@here.local` | 阿言向西 | Northwest travel posts and direct messages |
| `yunnan.orange@here.local` | 橙子去云南 | Yunnan memories and follower relationship |
| `beijing.aqi@here.local` | 北京阿琪 | Beijing city content and comments |
| `guangzhou.ming@here.local` | 明仔叹世界 | Guangzhou food and city memories |
| `qingdao.ran@here.local` | 冉冉看海 | Coastal content and comment likes |
| `changsha.xiaoyu@here.local` | 小雨吃长沙 | Changsha content and shared posts |
| `lhasa.feng@here.local` | 风从拉萨来 | Tibet travel content and video sample |

## Dataset rules

- The primary account has one deterministic memory in each of China's 34 province-level regions.
- Public and private visibility are mixed so both profile-map and feed privacy can be checked.
- Twelve social accounts publish 48 public memories across China, including four MP4 posts.
- Follow relationships cover following, follower-only and mutual states for profile and inbox testing.
- Every social post has five realistic comments, including two replies and seeded comment likes.
- Twelve direct-message conversations include text, unread states and shared-place posts.
- Seed photos are cached from Picsum in `uploads/seed/`; video uses a Samplelib test clip. Both have local generated fallbacks when network access is unavailable.
- Avatar illustrations use DiceBear test URLs. All third-party assets are development-only and must be replaced before production launch.
- IDs are deterministic and every record is upserted, so rerunning the seed does not duplicate data.
- Rerunning the seed also restores test accounts deleted or disabled by destructive QA scenarios.

## Run

```bash
DATABASE_URL=postgresql://postgres:postgres@127.0.0.1:5432/here npm run db:seed
```
