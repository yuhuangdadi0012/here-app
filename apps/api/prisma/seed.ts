import { PlaceType, PrismaClient } from '@prisma/client';
import { encodeGeohash } from '../src/modules/places/geohash';

const prisma = new PrismaClient();

const places = [
  { id: '10000000-0000-4000-8000-000000000001', name: '北京市', type: PlaceType.city, province: '北京市', city: '北京市', latitude: 39.9042, longitude: 116.4074, popularityScore: 100 },
  { id: '10000000-0000-4000-8000-000000000002', name: '故宫博物院', type: PlaceType.scenic_spot, province: '北京市', city: '北京市', district: '东城区', address: '景山前街4号', latitude: 39.9163, longitude: 116.3972, popularityScore: 98 },
  { id: '10000000-0000-4000-8000-000000000003', name: '三里屯太古里', type: PlaceType.building, province: '北京市', city: '北京市', district: '朝阳区', address: '三里屯路19号', latitude: 39.9367, longitude: 116.4547, popularityScore: 90 },
  { id: '10000000-0000-4000-8000-000000000004', name: '上海市', type: PlaceType.city, province: '上海市', city: '上海市', latitude: 31.2304, longitude: 121.4737, popularityScore: 100 },
  { id: '10000000-0000-4000-8000-000000000005', name: '外滩', type: PlaceType.scenic_spot, province: '上海市', city: '上海市', district: '黄浦区', address: '中山东一路', latitude: 31.24, longitude: 121.4904, popularityScore: 97 },
  { id: '10000000-0000-4000-8000-000000000006', name: '深圳市', type: PlaceType.city, province: '广东省', city: '深圳市', latitude: 22.5431, longitude: 114.0579, popularityScore: 96 },
  { id: '10000000-0000-4000-8000-000000000007', name: '深圳湾公园', type: PlaceType.scenic_spot, province: '广东省', city: '深圳市', district: '南山区', address: '滨海大道', latitude: 22.4869, longitude: 113.9492, popularityScore: 88 },
  { id: '10000000-0000-4000-8000-000000000008', name: '成都市', type: PlaceType.city, province: '四川省', city: '成都市', latitude: 30.5728, longitude: 104.0668, popularityScore: 94 }
];

async function main() {
  for (const place of places) {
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

main()
  .then(() => prisma.$disconnect())
  .catch(async (error) => {
    console.error(error);
    await prisma.$disconnect();
    process.exit(1);
  });
