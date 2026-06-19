const BASE32 = '0123456789bcdefghjkmnpqrstuvwxyz';

export function encodeGeohash(latitude: number, longitude: number, precision = 9) {
  let latitudeRange = [-90, 90];
  let longitudeRange = [-180, 180];
  let hash = '';
  let bit = 0;
  let value = 0;
  let useLongitude = true;

  while (hash.length < precision) {
    const range = useLongitude ? longitudeRange : latitudeRange;
    const coordinate = useLongitude ? longitude : latitude;
    const midpoint = (range[0] + range[1]) / 2;

    if (coordinate >= midpoint) {
      value = (value << 1) | 1;
      range[0] = midpoint;
    } else {
      value <<= 1;
      range[1] = midpoint;
    }

    useLongitude = !useLongitude;
    bit += 1;

    if (bit === 5) {
      hash += BASE32[value];
      bit = 0;
      value = 0;
    }
  }

  return hash;
}
