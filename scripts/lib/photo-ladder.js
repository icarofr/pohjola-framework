/** Width ladder for Stay Photos. optimize-images.js encodes these widths.
 *  The same numbers are written to Data.PhotoLadder so Picture does not
 *  keep a second copy. */
export const photoLadder = {
  widths: [400, 540, 720, 800, 1600],
  cardCap: 720,
  mosaicCap: 720,
  thumbCap: 400,
  bleedPreloadMin: 800,
  fallbackWidth: 720,
};
