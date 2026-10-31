/// Google Maps night style (dark theme). Based on Google's "Night" preset,
/// tuned to the app's dark palette (`YmPalette.dark`).
const darkMapStyle = '''
[
  {"elementType": "geometry", "stylers": [{"color": "#1d2026"}]},
  {"elementType": "labels.icon", "stylers": [{"visibility": "off"}]},
  {"elementType": "labels.text.fill", "stylers": [{"color": "#8a929c"}]},
  {"elementType": "labels.text.stroke", "stylers": [{"color": "#16191d"}]},
  {"featureType": "administrative", "elementType": "geometry", "stylers": [{"color": "#3a3f47"}]},
  {"featureType": "administrative.country", "elementType": "labels.text.fill", "stylers": [{"color": "#9aa1ab"}]},
  {"featureType": "administrative.locality", "elementType": "labels.text.fill", "stylers": [{"color": "#c3c8cf"}]},
  {"featureType": "poi", "elementType": "labels.text.fill", "stylers": [{"color": "#7d848e"}]},
  {"featureType": "poi.business", "stylers": [{"visibility": "off"}]},
  {"featureType": "poi.park", "elementType": "geometry", "stylers": [{"color": "#1b2a22"}]},
  {"featureType": "poi.park", "elementType": "labels.text.fill", "stylers": [{"color": "#5f7d68"}]},
  {"featureType": "road", "elementType": "geometry", "stylers": [{"color": "#2c3038"}]},
  {"featureType": "road", "elementType": "geometry.stroke", "stylers": [{"color": "#1f2228"}]},
  {"featureType": "road", "elementType": "labels.text.fill", "stylers": [{"color": "#9aa1ab"}]},
  {"featureType": "road.arterial", "elementType": "geometry", "stylers": [{"color": "#353a43"}]},
  {"featureType": "road.highway", "elementType": "geometry", "stylers": [{"color": "#4a4536"}]},
  {"featureType": "road.highway", "elementType": "geometry.stroke", "stylers": [{"color": "#2a271f"}]},
  {"featureType": "road.highway", "elementType": "labels.text.fill", "stylers": [{"color": "#d4c9a8"}]},
  {"featureType": "road.local", "elementType": "labels.text.fill", "stylers": [{"color": "#6f7680"}]},
  {"featureType": "transit", "elementType": "geometry", "stylers": [{"color": "#262a31"}]},
  {"featureType": "transit.station", "elementType": "labels.text.fill", "stylers": [{"color": "#8a929c"}]},
  {"featureType": "water", "elementType": "geometry", "stylers": [{"color": "#0f1a24"}]},
  {"featureType": "water", "elementType": "labels.text.fill", "stylers": [{"color": "#4d6378"}]},
  {"featureType": "water", "elementType": "labels.text.stroke", "stylers": [{"color": "#0f1a24"}]}
]
''';
