// Server-rendered copy kept out of the site's shared client dictionary.
import type { Locale } from './locales'

type Labels = {
  original: string
  mixing: {
    title: string
    light: string
    ink: string
    toggle: string
    alt: string
    note: string
  }
  dimensions: {
    title: string
    hue: string
    lightness: string
    chroma: string
    alt: string
    note: string
  }
  contrast: { title: string; toggle: string; alt: string; note: string }
}

export const studyLabels: Record<Locale, Labels> = {
  en: {
    original: 'Original illustration and credit',
    mixing: {
      title: 'Light and ink',
      light: 'Light',
      ink: 'Ink',
      toggle: 'Hide blue light and yellow ink',
      alt: 'Red and green light overlap in yellow. Cyan and magenta ink overlap in blue. Adding the third circle makes the centers white and black respectively.',
      note: 'Light adds up. Ink absorbs light. Compare the centers with two layers and with three. This model uses ideal inks. Real printers also use black ink.',
    },
    dimensions: {
      title: 'One change at a time',
      hue: 'Hue',
      lightness: 'Lightness',
      chroma: 'Chroma',
      alt: 'Three rows of eight samples. First the hue changes, then dark red becomes pale pink, then gray becomes vivid coral.',
      note: 'Read each row from left to right. One OKLCH coordinate changes while the other two stay fixed. At zero chroma, changing hue has no visible effect.',
    },
    contrast: {
      title: 'Are the two grays different?',
      toggle: 'Hide backgrounds',
      alt: 'Identical gray squares on red and green backgrounds, with the same gray shown separately below.',
      note: 'Both squares are sRGB #808080. Hide the backgrounds to compare them. The surrounding colors can change how the gray looks, even though its value stays the same.',
    },
  },
  es: {
    original: 'Ilustración original y créditos',
    mixing: {
      title: 'Luz y tinta',
      light: 'Luz',
      ink: 'Tinta',
      toggle: 'Ocultar la luz azul y la tinta amarilla',
      alt: 'La luz roja y la verde producen amarillo. Las tintas cian y magenta producen azul. Con el tercer círculo, los centros se vuelven blanco y negro, respectivamente.',
      note: 'La luz se suma. La tinta absorbe luz. Compara los centros con dos capas y con tres. El modelo supone tintas ideales. En la imprenta se usa también tinta negra.',
    },
    dimensions: {
      title: 'Un cambio a la vez',
      hue: 'Tono',
      lightness: 'Luminosidad',
      chroma: 'Croma',
      alt: 'Tres filas de ocho muestras. Primero varía el tono, después el rojo oscuro pasa a rosa claro y, por último, el gris pasa a coral intenso.',
      note: 'Lee cada fila de izquierda a derecha. Cambia una sola coordenada de OKLCH y las otras dos se mantienen fijas. Cuando el croma es cero, el tono no se percibe.',
    },
    contrast: {
      title: '¿Son distintos los dos grises?',
      toggle: 'Ocultar fondos',
      alt: 'Dos cuadrados grises idénticos sobre fondos rojo y verde. Debajo se muestra el mismo gris por separado.',
      note: 'Ambos cuadrados tienen el valor sRGB #808080. Oculta los fondos para compararlos. Los colores que los rodean pueden cambiar cómo percibes el gris aunque su valor siga siendo el mismo.',
    },
  },
  de: {
    original: 'Originalabbildung und Bildnachweis',
    mixing: {
      title: 'Licht und Druckfarbe',
      light: 'Licht',
      ink: 'Druckfarbe',
      toggle: 'Blaues Licht und gelbe Druckfarbe ausblenden',
      alt: 'Rotes und grünes Licht ergeben Gelb. Cyan und Magenta ergeben als Druckfarben Blau. Mit dem dritten Kreis wird die Mitte links weiß und rechts schwarz.',
      note: 'Licht addiert sich. Druckfarbe absorbiert Licht. Vergleiche die Mittelflächen bei zwei und drei Schichten. Das Modell verwendet ideale Farben. Im Druck kommt noch Schwarz hinzu.',
    },
    dimensions: {
      title: 'Nur eine Größe ändert sich',
      hue: 'Farbton',
      lightness: 'Helligkeit',
      chroma: 'Buntheit',
      alt: 'Drei Reihen mit je acht Farbfeldern. Zuerst wechselt der Farbton, dann wird Dunkelrot zu Hellrosa und schließlich Grau zu kräftigem Korallenrot.',
      note: 'Lies jede Reihe von links nach rechts. Eine OKLCH-Koordinate ändert sich, die anderen beiden bleiben konstant. Bei einer Buntheit von null ist kein Farbton sichtbar.',
    },
    contrast: {
      title: 'Zwei verschiedene Grautöne?',
      toggle: 'Hintergründe ausblenden',
      alt: 'Zwei identische graue Quadrate auf rotem und grünem Grund. Darunter ist dasselbe Grau einzeln abgebildet.',
      note: 'Beide Quadrate haben den sRGB-Wert #808080. Blende zum Vergleich die Hintergründe aus. Die umgebenden Farben können die Wirkung des Graus verändern, obwohl der Wert gleich bleibt.',
    },
  },
  fr: {
    original: 'Illustration originale et crédits',
    mixing: {
      title: 'Lumière et encre',
      light: 'Lumière',
      ink: 'Encre',
      toggle: 'Masquer la lumière bleue et l’encre jaune',
      alt: 'Les lumières rouge et verte donnent du jaune. Les encres cyan et magenta donnent du bleu. Avec le troisième cercle, le centre devient blanc à gauche et noir à droite.',
      note: 'Les lumières s’additionnent. L’encre absorbe la lumière. Comparez les centres avec deux puis trois couches. Ce modèle suppose des encres idéales. En imprimerie, on ajoute de l’encre noire.',
    },
    dimensions: {
      title: 'Un seul changement à la fois',
      hue: 'Teinte',
      lightness: 'Clarté',
      chroma: 'Chroma',
      alt: 'Trois rangées de huit échantillons. La teinte varie, puis le rouge foncé vire au rose pâle et enfin le gris passe au corail vif.',
      note: 'Lisez chaque rangée de gauche à droite. Une seule coordonnée OKLCH varie, les deux autres restent fixes. Lorsque le chroma est nul, la teinte est imperceptible.',
    },
    contrast: {
      title: 'Les deux gris sont-ils différents ?',
      toggle: 'Masquer les fonds',
      alt: 'Deux carrés gris identiques sur des fonds rouge et vert. Le même gris est présenté seul en dessous.',
      note: 'Les deux carrés ont la même valeur sRGB #808080. Masquez les fonds pour les comparer. Les couleurs qui les entourent peuvent modifier votre perception du gris, même si sa valeur reste identique.',
    },
  },
  id: {
    original: 'Ilustrasi asli dan kredit',
    mixing: {
      title: 'Cahaya dan tinta',
      light: 'Cahaya',
      ink: 'Tinta',
      toggle: 'Sembunyikan cahaya biru dan tinta kuning',
      alt: 'Cahaya merah dan hijau menghasilkan kuning. Tinta sian dan magenta menghasilkan biru. Dengan lingkaran ketiga, bagian tengah menjadi putih di kiri dan hitam di kanan.',
      note: 'Cahaya saling menambah. Tinta menyerap cahaya. Bandingkan bagian tengah saat ada dua dan tiga lapisan. Model ini menggunakan tinta ideal. Percetakan juga memakai tinta hitam.',
    },
    dimensions: {
      title: 'Satu perubahan tiap baris',
      hue: 'Rona',
      lightness: 'Kecerahan',
      chroma: 'Kroma',
      alt: 'Tiga baris berisi delapan sampel per baris. Pertama rona berubah, lalu merah tua menjadi merah muda pucat, dan terakhir abu-abu menjadi koral cerah.',
      note: 'Baca setiap baris dari kiri ke kanan. Satu koordinat OKLCH berubah dan dua lainnya tetap. Saat kroma bernilai nol, perubahan rona tidak terlihat.',
    },
    contrast: {
      title: 'Apakah kedua warna abu-abu ini berbeda?',
      toggle: 'Sembunyikan latar belakang',
      alt: 'Dua persegi abu-abu yang identik pada latar merah dan hijau. Warna abu-abu yang sama ditampilkan terpisah di bawahnya.',
      note: 'Kedua persegi memiliki nilai sRGB #808080. Sembunyikan latar belakang untuk membandingkannya. Warna di sekitarnya dapat mengubah kesan abu-abu meskipun nilainya tetap sama.',
    },
  },
}
