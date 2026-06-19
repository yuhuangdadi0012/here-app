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

## Dataset rules

- The primary account has one deterministic memory in each of China's 34 province-level regions.
- Public and private visibility are mixed so both profile-map and feed privacy can be checked.
- Four social accounts publish 12 additional public memories, including a real local MP4 playback sample.
- Follow relationships produce 4 followers, 3 following accounts and 3 mutual follows for the primary account.
- The primary account starts with likes and comments across the social posts.
- Four direct-message conversations include text messages, unread states and shared-place posts.
- Seed thumbnails are generated locally in `uploads/seed/`; they are synthetic QA assets, not production media.
- IDs are deterministic and every record is upserted, so rerunning the seed does not duplicate data.

## Run

```bash
DATABASE_URL=postgresql://postgres:postgres@127.0.0.1:5432/here npm run db:seed
```
