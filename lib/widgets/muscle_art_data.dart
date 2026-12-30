// GENERATED from art/front.png and art/back.png (see assets/body/manifest.json).
// Per-muscle layer rectangles (left, top, width, height) in a canvas of
// 474 x 900 pixels.

const int kMuscleArtWidth = 474;
const int kMuscleArtHeight = 900;

/// Layer rectangles per view, keyed by MuscleGroup name.
const Map<String, Map<String, List<int>>> kMuscleArtRects = {
  'front': {
    'upperChest': [159, 166, 156, 48],
    'lowerChest': [159, 203, 156, 42],
    'frontDelt': [141, 153, 193, 51],
    'lateralDelt': [124, 178, 227, 46],
    'biceps': [111, 211, 252, 92],
    'brachialis': [91, 236, 293, 74],
    'forearm': [62, 295, 350, 96],
    'abdominals': [198, 247, 79, 157],
    'obliques': [174, 256, 127, 110],
    'quads': [153, 437, 169, 155],
    'calves': [146, 650, 182, 177],
  },
  'back': {
    'upperBack': [173, 92, 129, 181],
    'lats': [164, 207, 146, 115],
    'lowerBack': [204, 279, 67, 108],
    'rearDelt': [175, 181, 125, 53],
    'lateralDelt': [124, 162, 227, 66],
    'triceps': [105, 211, 265, 89],
    'forearm': [51, 306, 372, 98],
    'glutes': [162, 370, 151, 95],
    'hamstrings': [155, 464, 165, 173],
    'calves': [145, 617, 185, 130],
  },
};
