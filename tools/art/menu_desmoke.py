# Paints the chimney smoke out of the holiday menu picture (the menu animates its own).
# Usage: uv run --with opencv-python-headless --with numpy python tools/art/menu_desmoke.py <picture> <out.jpg> <debug.jpg>
import sys, numpy as np, cv2
src, out, dbg = sys.argv[1:4]
im = cv2.imread(src)
gray = cv2.cvtColor(im, cv2.COLOR_BGR2GRAY).astype(np.float32)
hsv = cv2.cvtColor(im, cv2.COLOR_BGR2HSV)
lift = gray - cv2.GaussianBlur(gray, (0, 0), 30)
corr = np.zeros(gray.shape, np.uint8)
plumes = [
    ([(1084, 182), (1088, 150), (1100, 115), (1125, 85), (1160, 60), (1190, 40)], 34),
    ([(1221, 172), (1224, 150), (1236, 125), (1252, 105)], 18),
    ([(1496, 130), (1500, 115), (1512, 98), (1532, 80)], 16),
]
for pts, r in plumes[1:]:
    cv2.polylines(corr, [np.array(pts, np.int32)], False, 255, r * 2)
cv2.fillPoly(corr, [np.array([(1060, 184), (1112, 184), (1128, 145), (1165, 110), (1205, 75), (1210, 40), (1170, 30), (1120, 45), (1078, 85), (1058, 130)], np.int32)], 255)
smoke = ((lift > 1.5) & (hsv[:, :, 1] < 110)).astype(np.uint8) * 255
mask = corr.copy()
# keep each chimney and its roof: nothing below the chimney's top
for (pts, r), top in zip(plumes, [184, 176, 134]):
    x0 = pts[0][0] - r - 10
    mask[top:, x0:x0 + 2 * r + 20] = 0
res = cv2.inpaint(im, mask, 15, cv2.INPAINT_TELEA)
# soften the filled area so it doesn't look smeared
soft = cv2.GaussianBlur(mask, (0, 0), 6).astype(np.float32)[..., None] / 255
res = (res * (1 - soft) + cv2.GaussianBlur(res, (0, 0), 3) * soft).astype(np.uint8)
cv2.imwrite(out, res, [cv2.IMWRITE_JPEG_QUALITY, 94])
crop = np.vstack([im[0:230, 1000:1600], res[0:230, 1000:1600], cv2.cvtColor(mask[0:230, 1000:1600], cv2.COLOR_GRAY2BGR)])
cv2.imwrite(dbg, cv2.resize(crop, None, fx=1.1, fy=1.1))
