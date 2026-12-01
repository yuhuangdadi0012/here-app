import {
  MediaStatus,
  MediaType,
  NotificationType,
  PlaceType,
  PostContentType,
  PostStatus,
  PostType,
  PostVisibility,
  PrismaClient,
  UserStatus
} from '@prisma/client';
import { hash } from 'bcrypt';
import { execFileSync } from 'node:child_process';
import { existsSync, statSync } from 'node:fs';
import { mkdir, writeFile } from 'node:fs/promises';
import { resolve } from 'node:path';
import { deflateSync } from 'node:zlib';
import { encodeGeohash } from '../src/modules/places/geohash';

const prisma = new PrismaClient();
const testPassword = 'HereTest123!';
const uploadDirectory = resolve(__dirname, '../../../uploads/seed');

type ProvincePlace = {
  id: string;
  province: string;
  city: string;
  latitude: number;
  longitude: number;
};

const provincePlaces: ProvincePlace[] = [
  ['10000000-0000-4000-8000-000000000001', '北京市', '北京市', 39.9042, 116.4074],
  ['20000000-0000-4000-8000-000000000002', '天津市', '天津市', 39.3434, 117.3616],
  ['20000000-0000-4000-8000-000000000003', '河北省', '石家庄市', 38.0428, 114.5149],
  ['20000000-0000-4000-8000-000000000004', '山西省', '太原市', 37.8706, 112.5489],
  ['20000000-0000-4000-8000-000000000005', '内蒙古自治区', '呼和浩特市', 40.8426, 111.7492],
  ['20000000-0000-4000-8000-000000000006', '辽宁省', '沈阳市', 41.8057, 123.4315],
  ['20000000-0000-4000-8000-000000000007', '吉林省', '长春市', 43.8171, 125.3235],
  ['20000000-0000-4000-8000-000000000008', '黑龙江省', '哈尔滨市', 45.8038, 126.5349],
  ['10000000-0000-4000-8000-000000000004', '上海市', '上海市', 31.2304, 121.4737],
  ['20000000-0000-4000-8000-000000000010', '江苏省', '南京市', 32.0603, 118.7969],
  ['20000000-0000-4000-8000-000000000011', '浙江省', '杭州市', 30.2741, 120.1551],
  ['20000000-0000-4000-8000-000000000012', '安徽省', '合肥市', 31.8206, 117.2272],
  ['20000000-0000-4000-8000-000000000013', '福建省', '福州市', 26.0745, 119.2965],
  ['20000000-0000-4000-8000-000000000014', '江西省', '南昌市', 28.6829, 115.8582],
  ['20000000-0000-4000-8000-000000000015', '山东省', '济南市', 36.6512, 117.1201],
  ['20000000-0000-4000-8000-000000000016', '河南省', '郑州市', 34.7466, 113.6254],
  ['20000000-0000-4000-8000-000000000017', '湖北省', '武汉市', 30.5928, 114.3055],
  ['20000000-0000-4000-8000-000000000018', '湖南省', '长沙市', 28.2282, 112.9388],
  ['20000000-0000-4000-8000-000000000019', '广东省', '广州市', 23.1291, 113.2644],
  ['20000000-0000-4000-8000-000000000020', '广西壮族自治区', '南宁市', 22.817, 108.3665],
  ['20000000-0000-4000-8000-000000000021', '海南省', '海口市', 20.044, 110.1999],
  ['20000000-0000-4000-8000-000000000022', '重庆市', '重庆市', 29.563, 106.5516],
  ['10000000-0000-4000-8000-000000000008', '四川省', '成都市', 30.5728, 104.0668],
  ['20000000-0000-4000-8000-000000000024', '贵州省', '贵阳市', 26.647, 106.6302],
  ['20000000-0000-4000-8000-000000000025', '云南省', '昆明市', 25.0389, 102.7183],
  ['20000000-0000-4000-8000-000000000026', '西藏自治区', '拉萨市', 29.652, 91.1721],
  ['20000000-0000-4000-8000-000000000027', '陕西省', '西安市', 34.3416, 108.9398],
  ['20000000-0000-4000-8000-000000000028', '甘肃省', '兰州市', 36.0611, 103.8343],
  ['20000000-0000-4000-8000-000000000029', '青海省', '西宁市', 36.6171, 101.7782],
  ['20000000-0000-4000-8000-000000000030', '宁夏回族自治区', '银川市', 38.4872, 106.2309],
  ['20000000-0000-4000-8000-000000000031', '新疆维吾尔自治区', '乌鲁木齐市', 43.8256, 87.6168],
  ['20000000-0000-4000-8000-000000000032', '香港特别行政区', '香港', 22.3193, 114.1694],
  ['20000000-0000-4000-8000-000000000033', '澳门特别行政区', '澳门', 22.1987, 113.5439],
  ['20000000-0000-4000-8000-000000000034', '台湾省', '台北市', 25.033, 121.5654]
].map(([id, province, city, latitude, longitude]) => ({
  id: id as string,
  province: province as string,
  city: city as string,
  latitude: latitude as number,
  longitude: longitude as number
}));

const legacyPlaces = [
  { id: '10000000-0000-4000-8000-000000000002', name: '故宫博物院', type: PlaceType.scenic_spot, province: '北京市', city: '北京市', district: '东城区', address: '景山前街4号', latitude: 39.9163, longitude: 116.3972, popularityScore: 98 },
  { id: '10000000-0000-4000-8000-000000000003', name: '三里屯太古里', type: PlaceType.building, province: '北京市', city: '北京市', district: '朝阳区', address: '三里屯路19号', latitude: 39.9367, longitude: 116.4547, popularityScore: 90 },
  { id: '10000000-0000-4000-8000-000000000005', name: '外滩', type: PlaceType.scenic_spot, province: '上海市', city: '上海市', district: '黄浦区', address: '中山东一路', latitude: 31.24, longitude: 121.4904, popularityScore: 97 },
  { id: '10000000-0000-4000-8000-000000000006', name: '深圳市', type: PlaceType.city, province: '广东省', city: '深圳市', latitude: 22.5431, longitude: 114.0579, popularityScore: 96 },
  { id: '10000000-0000-4000-8000-000000000007', name: '深圳湾公园', type: PlaceType.scenic_spot, province: '广东省', city: '深圳市', district: '南山区', address: '滨海大道', latitude: 22.4869, longitude: 113.9492, popularityScore: 88 },
  { id: '10000000-0000-4000-8000-000000000009', name: '广州市第十三中学（文德校区）', type: PlaceType.school, province: '广东省', city: '广州市', district: '越秀区', address: '文德路83号', latitude: 23.1258, longitude: 113.2729, popularityScore: 94 }
];

const testUsers = [
  { id: '30000000-0000-4000-8000-000000000002', email: 'traveler.chen@here.local', nickname: '陈小路', city: '上海市', bio: '周末出发，把城市留在地图上。', avatarUrl: 'https://api.dicebear.com/9.x/notionists/png?seed=chen' },
  { id: '30000000-0000-4000-8000-000000000003', email: 'sichuan.girl@here.local', nickname: '川川', city: '成都市', bio: '爱山，也爱一碗热腾腾的小面。', avatarUrl: 'https://api.dicebear.com/9.x/notionists/png?seed=chuan' },
  { id: '30000000-0000-4000-8000-000000000004', email: 'coast.ning@here.local', nickname: '阿宁看海', city: '厦门市', bio: '沿着海岸线收集日落。', avatarUrl: 'https://api.dicebear.com/9.x/notionists/png?seed=ning' },
  { id: '30000000-0000-4000-8000-000000000005', email: 'north.zhou@here.local', nickname: '北方小周', city: '哈尔滨市', bio: '从北方出发，慢慢走遍中国。', avatarUrl: 'https://api.dicebear.com/9.x/notionists/png?seed=zhou' },
  { id: '30000000-0000-4000-8000-000000000006', email: 'hangzhou.mumu@here.local', nickname: '木木在杭州', city: '杭州市', bio: '西湖边散步，也记录雨后的街道。', avatarUrl: 'https://api.dicebear.com/9.x/notionists/png?seed=mumu' },
  { id: '30000000-0000-4000-8000-000000000007', email: 'xian.ayan@here.local', nickname: '阿言向西', city: '西安市', bio: '城墙、落日和西北公路。', avatarUrl: 'https://api.dicebear.com/9.x/notionists/png?seed=ayan' },
  { id: '30000000-0000-4000-8000-000000000008', email: 'yunnan.orange@here.local', nickname: '橙子去云南', city: '昆明市', bio: '把四季如春装进每一段回忆。', avatarUrl: 'https://api.dicebear.com/9.x/notionists/png?seed=orange' },
  { id: '30000000-0000-4000-8000-000000000009', email: 'beijing.aqi@here.local', nickname: '北京阿琪', city: '北京市', bio: '胡同里的咖啡和凌晨的长安街。', avatarUrl: 'https://api.dicebear.com/9.x/notionists/png?seed=aqi' },
  { id: '30000000-0000-4000-8000-000000000010', email: 'guangzhou.ming@here.local', nickname: '明仔叹世界', city: '广州市', bio: '认真吃饭，也认真看看世界。', avatarUrl: 'https://api.dicebear.com/9.x/notionists/png?seed=ming' },
  { id: '30000000-0000-4000-8000-000000000011', email: 'qingdao.ran@here.local', nickname: '冉冉看海', city: '青岛市', bio: '海风到过的地方都有故事。', avatarUrl: 'https://api.dicebear.com/9.x/notionists/png?seed=ran' },
  { id: '30000000-0000-4000-8000-000000000012', email: 'changsha.xiaoyu@here.local', nickname: '小雨吃长沙', city: '长沙市', bio: '烟火气是城市最好的滤镜。', avatarUrl: 'https://api.dicebear.com/9.x/notionists/png?seed=xiaoyu' },
  { id: '30000000-0000-4000-8000-000000000013', email: 'lhasa.feng@here.local', nickname: '风从拉萨来', city: '拉萨市', bio: '慢一点，去看云和远山。', avatarUrl: 'https://api.dicebear.com/9.x/notionists/png?seed=feng' }
];

async function upsertPlaces() {
  for (const [index, place] of provincePlaces.entries()) {
    await prisma.place.upsert({
      where: { id: place.id },
      update: {
        name: place.city,
        province: place.province,
        city: place.city,
        latitude: place.latitude,
        longitude: place.longitude,
        geohash: encodeGeohash(place.latitude, place.longitude)
      },
      create: {
        id: place.id,
        name: place.city,
        type: PlaceType.city,
        country: '中国',
        province: place.province,
        city: place.city,
        latitude: place.latitude,
        longitude: place.longitude,
        geohash: encodeGeohash(place.latitude, place.longitude),
        popularityScore: 100 - index * 0.7
      }
    });
  }

  for (const place of legacyPlaces) {
    await prisma.place.upsert({
      where: { id: place.id },
      update: place,
      create: {
        ...place,
        country: '中国',
        geohash: encodeGeohash(place.latitude, place.longitude)
      }
    });
  }
}

async function upsertUsers() {
  const passwordHash = await hash(testPassword, 10);
  const currentUser = await prisma.user.upsert({
    where: { email: 'ios-test@here.local' },
    update: {
      hereId: '80000001',
      nickname: 'Here测试员',
      bio: '把去过的地方，慢慢留成一张地图。',
      country: '中国',
      city: '北京市',
      gender: 'unspecified',
      birthday: new Date('1995-06-15'),
      interests: ['旅行', '校园', '摄影', '城市漫步'],
      status: UserStatus.active
    },
    create: {
      id: '30000000-0000-4000-8000-000000000001',
      hereId: '80000001',
      email: 'ios-test@here.local',
      passwordHash,
      nickname: 'Here测试员',
      bio: '把去过的地方，慢慢留成一张地图。',
      country: '中国',
      city: '北京市',
      gender: 'unspecified',
      birthday: new Date('1995-06-15'),
      interests: ['旅行', '校园', '摄影', '城市漫步']
    }
  });

  const socialUsers = [];
  for (const user of testUsers) {
    const profileIndex = testUsers.indexOf(user);
    socialUsers.push(await prisma.user.upsert({
      where: { email: user.email },
      update: {
        nickname: user.nickname,
        hereId: String(80000002 + profileIndex),
        bio: user.bio,
        avatarUrl: user.avatarUrl,
        country: '中国',
        city: user.city,
        gender: profileIndex % 2 === 0 ? 'female' : 'male',
        birthday: new Date(Date.UTC(1992 + profileIndex % 9, profileIndex % 12, 5 + profileIndex)),
        interests: [['旅行', '摄影'], ['美食', '校园'], ['海边', '视频'], ['城市', '历史']][profileIndex % 4],
        status: UserStatus.active
      },
      create: {
        ...user,
        hereId: String(80000002 + profileIndex),
        passwordHash,
        country: '中国',
        gender: profileIndex % 2 === 0 ? 'female' : 'male',
        birthday: new Date(Date.UTC(1992 + profileIndex % 9, profileIndex % 12, 5 + profileIndex)),
        interests: [['旅行', '摄影'], ['美食', '校园'], ['海边', '视频'], ['城市', '历史']][profileIndex % 4]
      }
    }));
  }

  return { currentUser, socialUsers };
}

async function seedRelationships(currentUserId: string, socialUserIds: string[]) {
  const pairs: string[][] = [];
  for (const [index, userId] of socialUserIds.entries()) {
    if (index < 9) pairs.push([currentUserId, userId]);
    if (index < 7 || index % 2 === 0) pairs.push([userId, currentUserId]);
    pairs.push([userId, socialUserIds[(index + 1) % socialUserIds.length]]);
    pairs.push([userId, socialUserIds[(index + 4) % socialUserIds.length]]);
  }

  for (const [followerId, followingId] of pairs) {
    await prisma.follow.upsert({
      where: { followerId_followingId: { followerId, followingId } },
      update: {},
      create: { followerId, followingId }
    });
  }
}

async function seedProvincePosts(currentUserId: string) {
  await mkdir(uploadDirectory, { recursive: true });

  for (const [index, place] of provincePlaces.entries()) {
    const ordinal = index + 1;
    const postId = deterministicId('40000000', ordinal);
    const mediaId = deterministicId('50000000', ordinal);
    const fileName = `province-${String(ordinal).padStart(2, '0')}.png`;
    const image = createTravelPoster(index);
    await writeFile(resolve(uploadDirectory, fileName), image);
    const shotAt = new Date(Date.UTC(2024 + (index % 3), index % 12, 2 + (index % 24), 8, 0, 0));
    const isPublic = index % 5 === 0 || index >= 31;

    await prisma.post.upsert({
      where: { id: postId },
      update: {
        userId: currentUserId,
        type: PostType.photo,
        contentType: PostContentType.travel,
        title: `${place.province}足迹`,
        description: `在${place.city}留下的一段测试回忆，用来验证全国足迹地图。`,
        visibility: isPublic ? PostVisibility.public : PostVisibility.private,
        placeId: place.id,
        latitude: place.latitude,
        longitude: place.longitude,
        geohash: encodeGeohash(place.latitude, place.longitude),
        shotAt,
        publishedAt: shotAt,
        status: PostStatus.published,
        likeCount: isPublic ? 18 + (index * 37) % 480 : 0,
        commentCount: isPublic ? (index * 7) % 46 : 0,
        shareCount: isPublic ? (index * 3) % 22 : 0,
        viewCount: 260 + index * 91
      },
      create: {
        id: postId,
        userId: currentUserId,
        type: PostType.photo,
        contentType: PostContentType.travel,
        title: `${place.province}足迹`,
        description: `在${place.city}留下的一段测试回忆，用来验证全国足迹地图。`,
        visibility: isPublic ? PostVisibility.public : PostVisibility.private,
        placeId: place.id,
        latitude: place.latitude,
        longitude: place.longitude,
        geohash: encodeGeohash(place.latitude, place.longitude),
        shotAt,
        publishedAt: shotAt,
        status: PostStatus.published,
        likeCount: isPublic ? 18 + (index * 37) % 480 : 0,
        commentCount: isPublic ? (index * 7) % 46 : 0,
        shareCount: isPublic ? (index * 3) % 22 : 0,
        viewCount: 260 + index * 91
      }
    });

    await prisma.mediaAsset.upsert({
      where: { id: mediaId },
      update: {
        postId,
        userId: currentUserId,
        mediaType: MediaType.image,
        originalUrl: `/uploads/seed/${fileName}`,
        width: 360,
        height: 480,
        sizeBytes: BigInt(image.length),
        status: MediaStatus.ready
      },
      create: {
        id: mediaId,
        postId,
        userId: currentUserId,
        mediaType: MediaType.image,
        originalUrl: `/uploads/seed/${fileName}`,
        width: 360,
        height: 480,
        sizeBytes: BigInt(image.length),
        status: MediaStatus.ready
      }
    });
  }
}

async function seedSocialPosts(socialUserIds: string[], realPhotoFiles: string[], hasVideo: boolean) {
  let sequence = 1;
  for (const [userIndex, userId] of socialUserIds.entries()) {
    for (let itemIndex = 0; itemIndex < 4; itemIndex += 1) {
      const placeIndex = (userIndex * 8 + itemIndex * 5 + 3) % provincePlaces.length;
      const place = provincePlaces[placeIndex];
      const postId = deterministicId('41000000', sequence);
      const mediaId = deterministicId('51000000', sequence);
      const fileName = realPhotoFiles[sequence - 1] ?? `province-${String(placeIndex + 1).padStart(2, '0')}.png`;
      const shotAt = new Date(Date.now() - sequence * 3 * 60 * 60 * 1000);
      const imageSize = statSync(resolve(uploadDirectory, fileName)).size;

      const isVideo = hasVideo && itemIndex === 0 && userIndex % 3 === 0;
      const contentTypes = [
        PostContentType.activity,
        PostContentType.travel,
        PostContentType.restaurant,
        PostContentType.scenic,
        PostContentType.daily
      ];
      const contentType = contentTypes[(sequence - 1) % contentTypes.length];
      await prisma.post.upsert({
        where: { id: postId },
        update: {
          userId,
          type: isVideo ? PostType.video : PostType.photo,
          contentType,
          title: `${place.city}的${isVideo ? '此刻' : '回忆'}`,
          description: socialCaptions[(sequence - 1) % socialCaptions.length],
          visibility: PostVisibility.public,
          placeId: place.id,
          latitude: place.latitude,
          longitude: place.longitude,
          geohash: encodeGeohash(place.latitude, place.longitude),
          shotAt,
          publishedAt: shotAt,
          status: PostStatus.published,
          likeCount: 80 + sequence * 29,
          commentCount: 5,
          shareCount: 2 + sequence,
          viewCount: 900 + sequence * 121
        },
        create: {
          id: postId,
          userId,
          type: isVideo ? PostType.video : PostType.photo,
          contentType,
          title: `${place.city}的${isVideo ? '此刻' : '回忆'}`,
          description: socialCaptions[(sequence - 1) % socialCaptions.length],
          visibility: PostVisibility.public,
          placeId: place.id,
          latitude: place.latitude,
          longitude: place.longitude,
          geohash: encodeGeohash(place.latitude, place.longitude),
          shotAt,
          publishedAt: shotAt,
          status: PostStatus.published,
          likeCount: 80 + sequence * 29,
          commentCount: 5,
          shareCount: 2 + sequence,
          viewCount: 900 + sequence * 121
        }
      });

      await prisma.mediaAsset.upsert({
        where: { id: mediaId },
        update: {
          postId,
          userId,
          mediaType: isVideo ? MediaType.video : MediaType.image,
          originalUrl: isVideo ? '/uploads/seed/memory-video.mp4' : `/uploads/seed/${fileName}`,
          thumbnailUrl: isVideo ? `/uploads/seed/${fileName}` : null,
          width: 360,
          height: 480,
          sizeBytes: BigInt(isVideo ? statSync(resolve(uploadDirectory, 'memory-video.mp4')).size : imageSize),
          duration: isVideo ? 3 : null,
          status: MediaStatus.ready
        },
        create: {
          id: mediaId,
          postId,
          userId,
          mediaType: isVideo ? MediaType.video : MediaType.image,
          originalUrl: isVideo ? '/uploads/seed/memory-video.mp4' : `/uploads/seed/${fileName}`,
          thumbnailUrl: isVideo ? `/uploads/seed/${fileName}` : null,
          width: 360,
          height: 480,
          sizeBytes: BigInt(isVideo ? statSync(resolve(uploadDirectory, 'memory-video.mp4')).size : imageSize),
          duration: isVideo ? 3 : null,
          status: MediaStatus.ready
        }
      });
      sequence += 1;
    }
  }
}

async function seedSchoolPosts(socialUserIds: string[], realPhotoFiles: string[], hasVideo: boolean) {
  const placeId = '10000000-0000-4000-8000-000000000009';
  const samples = [
    ['初二1016班 2024运动会', '那一年接力赛结束后，全班在操场留下的合照。'],
    ['2019级毕业晚会', '文德校区礼堂里的最后一首歌。'],
    ['校园艺术节', '初一3班舞台记录与后台花絮。'],
    ['老教学楼的午后', '放学铃响之前，走廊里安静的五分钟。'],
    ['校友篮球赛', '2022届校友回到熟悉的球场。'],
    ['1016班同学会', '回答共同记忆问题后才可以查看的班级相册。'],
    ['文德路开学第一天', '新学期从校门口的一张照片开始。'],
    ['校园广播站日常', '午休时录下的一段现场视频。']
  ];
  const answerHash = await hash('李老师', 10);
  for (const [index, [title, description]] of samples.entries()) {
    const postId = deterministicId('42000000', index + 1);
    const mediaId = deterministicId('53000000', index + 1);
    const isLocked = index === 5;
    const isVideo = hasVideo && (index === 1 || index === 7);
    const fileName = realPhotoFiles[12 + index] ?? 'province-19.png';
    const shotAt = new Date(Date.UTC(2019 + index % 6, 5 + index % 5, 10 + index, 9, 30));
    await prisma.post.upsert({
      where: { id: postId },
      update: {
        userId: socialUserIds[index % socialUserIds.length], type: isVideo ? PostType.video : PostType.photo,
        contentType: PostContentType.school,
        title, description, visibility: isLocked ? PostVisibility.answer_required : PostVisibility.public,
        accessQuestion: isLocked ? '初二1016班班主任的名字？' : null,
        accessAnswerHash: isLocked ? answerHash : null,
        placeId, latitude: 23.1258, longitude: 113.2729, geohash: encodeGeohash(23.1258, 113.2729),
        shotAt, publishedAt: shotAt, status: PostStatus.published,
        likeCount: 180 + index * 137, commentCount: 8 + index * 3, shareCount: 3 + index * 4, viewCount: 1800 + index * 920
      },
      create: {
        id: postId, userId: socialUserIds[index % socialUserIds.length], type: isVideo ? PostType.video : PostType.photo,
        contentType: PostContentType.school,
        title, description, visibility: isLocked ? PostVisibility.answer_required : PostVisibility.public,
        accessQuestion: isLocked ? '初二1016班班主任的名字？' : null,
        accessAnswerHash: isLocked ? answerHash : null,
        placeId, latitude: 23.1258, longitude: 113.2729, geohash: encodeGeohash(23.1258, 113.2729),
        shotAt, publishedAt: shotAt, status: PostStatus.published,
        likeCount: 180 + index * 137, commentCount: 8 + index * 3, shareCount: 3 + index * 4, viewCount: 1800 + index * 920
      }
    });
    const mediaPath = isVideo ? 'memory-video.mp4' : fileName;
    await prisma.mediaAsset.upsert({
      where: { id: mediaId },
      update: { postId, userId: socialUserIds[index % socialUserIds.length], mediaType: isVideo ? MediaType.video : MediaType.image, originalUrl: `/uploads/seed/${mediaPath}`, thumbnailUrl: isVideo ? `/uploads/seed/${fileName}` : null, sizeBytes: BigInt(statSync(resolve(uploadDirectory, mediaPath)).size), status: MediaStatus.ready },
      create: { id: mediaId, postId, userId: socialUserIds[index % socialUserIds.length], mediaType: isVideo ? MediaType.video : MediaType.image, originalUrl: `/uploads/seed/${mediaPath}`, thumbnailUrl: isVideo ? `/uploads/seed/${fileName}` : null, sizeBytes: BigInt(statSync(resolve(uploadDirectory, mediaPath)).size), status: MediaStatus.ready }
    });
  }
}

const socialCaptions = [
  '今天的风刚刚好，路过的人都慢了下来。#此刻',
  '翻到这张旧照片，才发现那天的光一直记得。#回忆',
  '没有计划的一次散步，却遇见了最喜欢的街角。',
  '如果你也来这里，记得把傍晚留给自己。',
  '城市很大，这一刻刚好属于我。',
  '相册里的时间不会走远，它只是换了一个地点等我。'
];

async function prepareSocialPhotos(count: number) {
  const files: string[] = [];
  for (let sequence = 1; sequence <= count; sequence += 1) {
    const fileName = `social-${String(sequence).padStart(2, '0')}.jpg`;
    const filePath = resolve(uploadDirectory, fileName);
    if (!existsSync(filePath)) {
      try {
        const response = await fetch(`https://picsum.photos/seed/here-${sequence}/540/720`, {
          signal: AbortSignal.timeout(12_000)
        });
        if (!response.ok) throw new Error(`photo ${response.status}`);
        await writeFile(filePath, Buffer.from(await response.arrayBuffer()));
      } catch {
        files.push(`province-${String((sequence - 1) % provincePlaces.length + 1).padStart(2, '0')}.png`);
        continue;
      }
    }
    files.push(fileName);
  }
  return files;
}

async function createSeedVideo() {
  const input = resolve(uploadDirectory, 'province-04.png');
  const output = resolve(uploadDirectory, 'memory-video.mp4');
  const hasRealClip = existsSync(output) && statSync(output).size > 500_000;
  if (!hasRealClip) {
    try {
      const response = await fetch('https://samplelib.com/lib/preview/mp4/sample-5s.mp4', {
        signal: AbortSignal.timeout(20_000)
      });
      if (!response.ok) throw new Error(`video ${response.status}`);
      await writeFile(output, Buffer.from(await response.arrayBuffer()));
    } catch {
      // FFmpeg fallback below keeps local development reproducible without network access.
    }
  }
  if (existsSync(output)) return true;
  if (!existsSync(input)) return false;
  try {
    execFileSync('ffmpeg', [
      '-y', '-loop', '1', '-i', input,
      '-vf', "zoompan=z='min(zoom+0.0015,1.12)':d=90:s=360x480:fps=30,format=yuv420p",
      '-t', '3', '-c:v', 'libx264', '-pix_fmt', 'yuv420p', '-movflags', '+faststart', output
    ], { stdio: 'ignore' });
    return true;
  } catch {
    return false;
  }
}

async function seedSocialInteractions(currentUserId: string, socialUserIds: string[]) {
  let commentSequence = 1;
  const commentTexts = [
    '这个机位太好看了，请问几点去光线最好？',
    '看完立刻加入我的下一站清单。',
    '原来这里还有这一面，拍得很有故事感。',
    '去年也来过，看到画面一下想起当时的风。',
    '先替未来的自己收藏这段回忆。'
  ];
  for (let postSequence = 1; postSequence <= socialUserIds.length * 4; postSequence += 1) {
    const postId = deterministicId('41000000', postSequence);
    await prisma.postLike.upsert({
      where: { userId_postId: { userId: currentUserId, postId } },
      update: {},
      create: { userId: currentUserId, postId }
    });
    let firstCommentId = '';
    for (let item = 0; item < 5; item += 1) {
      const authorId = socialUserIds[(postSequence + item) % socialUserIds.length];
      const id = deterministicId('52000000', commentSequence);
      if (item === 0) firstCommentId = id;
      const parentId = item >= 3 ? firstCommentId : null;
      await prisma.comment.upsert({
        where: { id },
        update: {
          userId: authorId,
          postId,
          parentId,
          text: commentTexts[item],
          likeCount: (postSequence * (item + 3)) % 86
        },
        create: {
          id,
          userId: authorId,
          postId,
          parentId,
          text: commentTexts[item],
          likeCount: (postSequence * (item + 3)) % 86,
          createdAt: new Date(Date.now() - (postSequence * 11 + item) * 60 * 1000)
        }
      });
      if (item < 2) {
        await prisma.commentLike.upsert({
          where: { userId_commentId: { userId: currentUserId, commentId: id } },
          update: {},
          create: { userId: currentUserId, commentId: id }
        });
      }
      commentSequence += 1;
    }
  }

  for (const [index, friendId] of socialUserIds.entries()) {
    const ordinal = index + 1;
    const conversationId = deterministicId('60000000', ordinal);
    await prisma.conversation.upsert({
      where: { id: conversationId },
      update: {},
      create: { id: conversationId }
    });
    for (const [memberIndex, userId] of [currentUserId, friendId].entries()) {
      await prisma.conversationMember.upsert({
        where: { conversationId_userId: { conversationId, userId } },
        update: {},
        create: {
          id: deterministicId('61000000', index * 2 + memberIndex + 1),
          conversationId,
          userId,
          lastReadAt: memberIndex === 0 ? new Date(Date.UTC(2026, 5, 18, 10, 0, 0)) : null
        }
      });
    }

    const friendPostId = deterministicId('41000000', index * 4 + 1);
    const myPostId = deterministicId('40000000', (index * 5) % provincePlaces.length + 1);
    const messages = [
      { senderId: friendId, text: '刚刚在这里留下一段回忆，分享给你看看。', postId: friendPostId },
      { senderId: currentUserId, text: '看到了，这个地点很适合周末去。', postId: null },
      { senderId: friendId, text: '下次一起走走，我把路线也发给你。', postId: null },
      { senderId: currentUserId, text: '这是我之前去过的地方。', postId: myPostId }
    ];
    for (const [messageIndex, message] of messages.entries()) {
      const id = deterministicId('62000000', index * 4 + messageIndex + 1);
      await prisma.message.upsert({
        where: { id },
        update: message,
        create: {
          id,
          conversationId,
          ...message,
          createdAt: new Date(Date.UTC(2026, 5, 18, 9 + index, messageIndex * 7, 0))
        }
      });
    }
  }
}

async function seedNotifications(currentUserId: string, socialUserIds: string[]) {
  const samples = [
    { type: NotificationType.like, title: '收到新的赞', body: '陈小路赞了你在上海留下的回忆', actorId: socialUserIds[0] },
    { type: NotificationType.comment, title: '收到新评论', body: '川川：这个地方我也去过', actorId: socialUserIds[1] },
    { type: NotificationType.follow, title: '新粉丝', body: '阿宁看海关注了你', actorId: socialUserIds[2] },
    { type: NotificationType.system, title: '地图已更新', body: '你的全国回忆地图已经整理完成', actorId: null }
  ];
  for (const [index, sample] of samples.entries()) {
    const id = deterministicId('63000000', index + 1);
    await prisma.notification.upsert({
      where: { id },
      update: sample,
      create: {
        id,
        recipientId: currentUserId,
        postId: index < 2 ? deterministicId('40000000', index + 1) : null,
        ...sample,
        isRead: index > 1,
        createdAt: new Date(Date.UTC(2026, 5, 19, 12 + index, 0, 0))
      }
    });
  }
}

function deterministicId(prefix: string, sequence: number) {
  return `${prefix}-0000-4000-8000-${String(sequence).padStart(12, '0')}`;
}

function createTravelPoster(index: number) {
  const width = 360;
  const height = 480;
  const rowSize = 1 + width * 3;
  const raw = Buffer.alloc(rowSize * height);
  const sky = hslToRgb((index * 41 + 185) % 360, 0.62, 0.66);
  const horizon = hslToRgb((index * 53 + 28) % 360, 0.58, 0.43);
  const ground = hslToRgb((index * 31 + 112) % 360, 0.48, 0.28);

  for (let y = 0; y < height; y += 1) {
    raw[y * rowSize] = 0;
    for (let x = 0; x < width; x += 1) {
      const ridge = height * 0.58 + Math.sin(x / 37 + index) * 34 + Math.sin(x / 83) * 22;
      const blend = Math.min(1, y / height);
      let color = mix(sky, horizon, blend * 0.72);
      if (y > ridge) color = mix(horizon, ground, Math.min(1, (y - ridge) / 170));

      const sunX = width * (0.25 + (index % 5) * 0.12);
      const sunY = height * (0.18 + (index % 3) * 0.05);
      const sunDistance = Math.hypot(x - sunX, y - sunY);
      if (sunDistance < 48) color = mix(color, [255, 229, 151], 1 - sunDistance / 48);

      const mist = Math.sin((x + y + index * 19) / 23) * 5;
      const offset = y * rowSize + 1 + x * 3;
      raw[offset] = clamp(color[0] + mist);
      raw[offset + 1] = clamp(color[1] + mist);
      raw[offset + 2] = clamp(color[2] + mist);
    }
  }

  const header = Buffer.alloc(13);
  header.writeUInt32BE(width, 0);
  header.writeUInt32BE(height, 4);
  header[8] = 8;
  header[9] = 2;
  return Buffer.concat([
    Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]),
    pngChunk('IHDR', header),
    pngChunk('IDAT', deflateSync(raw)),
    pngChunk('IEND', Buffer.alloc(0))
  ]);
}

function hslToRgb(hue: number, saturation: number, lightness: number): [number, number, number] {
  const chroma = (1 - Math.abs(2 * lightness - 1)) * saturation;
  const section = hue / 60;
  const secondary = chroma * (1 - Math.abs(section % 2 - 1));
  const values: [number, number, number] = section < 1 ? [chroma, secondary, 0]
    : section < 2 ? [secondary, chroma, 0]
      : section < 3 ? [0, chroma, secondary]
        : section < 4 ? [0, secondary, chroma]
          : section < 5 ? [secondary, 0, chroma]
            : [chroma, 0, secondary];
  const match = lightness - chroma / 2;
  return values.map((value) => Math.round((value + match) * 255)) as [number, number, number];
}

function mix(first: [number, number, number], second: [number, number, number], amount: number): [number, number, number] {
  return first.map((value, index) => Math.round(value + (second[index] - value) * amount)) as [number, number, number];
}

function clamp(value: number) {
  return Math.max(0, Math.min(255, Math.round(value)));
}

function pngChunk(type: string, data: Buffer) {
  const typeBuffer = Buffer.from(type, 'ascii');
  const length = Buffer.alloc(4);
  length.writeUInt32BE(data.length, 0);
  const checksum = Buffer.alloc(4);
  checksum.writeUInt32BE(crc32(Buffer.concat([typeBuffer, data])), 0);
  return Buffer.concat([length, typeBuffer, data, checksum]);
}

function crc32(buffer: Buffer) {
  let crc = 0xffffffff;
  for (const byte of buffer) {
    crc ^= byte;
    for (let bit = 0; bit < 8; bit += 1) {
      crc = (crc >>> 1) ^ (crc & 1 ? 0xedb88320 : 0);
    }
  }
  return (crc ^ 0xffffffff) >>> 0;
}

async function main() {
  await upsertPlaces();
  const { currentUser, socialUsers } = await upsertUsers();
  await seedRelationships(currentUser.id, socialUsers.map(({ id }) => id));
  await seedProvincePosts(currentUser.id);
  const realPhotoFiles = await prepareSocialPhotos(socialUsers.length * 4);
  const hasVideo = await createSeedVideo();
  await seedSocialPosts(socialUsers.map(({ id }) => id), realPhotoFiles, hasVideo);
  await seedSchoolPosts(socialUsers.map(({ id }) => id), realPhotoFiles, hasVideo);
  await seedSocialInteractions(currentUser.id, socialUsers.map(({ id }) => id));
  await seedNotifications(currentUser.id, socialUsers.map(({ id }) => id));
  console.log(`Seeded ${provincePlaces.length} province-level memories and ${socialUsers.length} social test accounts.`);
}

main()
  .then(() => prisma.$disconnect())
  .catch(async (error) => {
    console.error(error);
    await prisma.$disconnect();
    process.exit(1);
  });
