"""Genera el logotipo de ejemplo «Selva Salvaje» (512 x 512, PNG) con Pillow.
Uso: python scripts/crear_logo_ejemplo.py <ruta_de_salida>
"""
import sys
from PIL import Image, ImageDraw


def main(ruta: str) -> None:
    n = 512
    img = Image.new("RGBA", (n, n), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    # Sol poniente y franjas de selva en silueta.
    d.ellipse((56, 56, 456, 456), fill=(14, 38, 30, 255))
    d.ellipse((136, 112, 376, 352), fill=(224, 162, 58, 255))
    d.rectangle((0, 300, n, n), fill=(14, 38, 30, 255))
    for x, alto, ancho in ((96, 210, 34), (210, 250, 40), (330, 190, 30), (420, 150, 26)):
        d.rectangle((x - ancho // 2, 300 - alto // 3, x + ancho // 2, 330), fill=(74, 52, 34, 255))
        for dx, dy, r in ((-40, 10, 46), (40, 10, 46), (0, -18, 52), (0, 26, 48)):
            d.ellipse((x + dx - r, 300 - alto // 3 + dy - r, x + dx + r, 300 - alto // 3 + dy + r),
                      fill=(46, 122, 62, 255))
    d.polygon([(0, 330), (n, 330), (n, n), (0, n)], fill=(24, 78, 46, 255))
    img.save(ruta)


if __name__ == "__main__":
    main(sys.argv[1])
