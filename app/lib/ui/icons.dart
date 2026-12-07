import 'dart:math' as math;
import 'package:flutter/widgets.dart';
import 'package:path_drawing/path_drawing.dart';

/// Icono propio de Kairo: trazado en una rejilla de 24×24, solo línea (sin rellenos),
/// extremos y uniones redondeados. Los puntos se dibujan con segmentos de 0,01.
class KIconData {
  const KIconData(this.d);
  final String d;
}

/// Set de iconos de Kairo, dibujado desde cero.
abstract final class KI {
  static const add = KIconData('M12 5.5v13 M5.5 12h13');
  static const close = KIconData('M7 7l10 10 M17 7L7 17');
  static const check = KIconData('M5.5 12.5l4.2 4.2L18.5 8');
  static const minus = KIconData('M6.5 12h11');
  static const chevronRight = KIconData('M10 6.5l5.5 5.5-5.5 5.5');
  static const chevronUp = KIconData('M6.5 14.5L12 9l5.5 5.5');
  static const chevronDown = KIconData('M6.5 9.5L12 15l5.5-5.5');
  static const arrowUp = KIconData('M12 18.5v-13 M7 10.5l5-5 5 5');
  static const arrowBack = KIconData('M18.5 12h-13 M10.5 7l-5 5 5 5');

  static const compose = KIconData(
      'M11 5.5H7A1.5 1.5 0 0 0 5.5 7v10A1.5 1.5 0 0 0 7 18.5h10a1.5 1.5 0 0 0 1.5-1.5v-4 M16.6 5.1a1.55 1.55 0 0 1 2.2 2.2l-6.6 6.6-2.9.7.7-2.9Z');
  static const sidebar = KIconData('M6 5h12a2 2 0 0 1 2 2v10a2 2 0 0 1-2 2H6a2 2 0 0 1-2-2V7a2 2 0 0 1 2-2Z M9.5 5v14 M6.5 8.5h1');
  static const search = KIconData('M10.75 5a5.75 5.75 0 1 1 0 11.5a5.75 5.75 0 1 1 0-11.5Z M15 15l4.5 4.5');
  static const searchOff = KIconData('M10.75 5a5.75 5.75 0 1 1 0 11.5a5.75 5.75 0 1 1 0-11.5Z M15 15l4.5 4.5 M8.5 10.75h4.5');
  static const sliders = KIconData(
      'M4.5 8h8 M17.5 8h2 M4.5 16h2 M11.5 16h8 M15 5.75a2.25 2.25 0 1 1 0 4.5a2.25 2.25 0 1 1 0-4.5Z M9 13.75a2.25 2.25 0 1 1 0 4.5a2.25 2.25 0 1 1 0-4.5Z');
  static const trash = KIconData(
      'M5 7.5h14 M10 4.5h4 M7 7.5l.75 10.6A1.6 1.6 0 0 0 9.35 19.5h5.3a1.6 1.6 0 0 0 1.6-1.4L17 7.5 M10.5 11v5 M13.5 11v5');
  static const refresh = KIconData('M18.5 12a6.5 6.5 0 1 1-1.9-4.6 M18.5 5v3.5H15');
  static const restore = KIconData('M5.5 12a6.5 6.5 0 1 0 1.9-4.6 M5.5 5v3.5H9 M12 9v3.2l2.2 1.3');
  static const download = KIconData('M12 5v9.5 M8 10.5l4 4 4-4 M5.5 18.5h13');
  static const stop = KIconData('M8 7h8a1 1 0 0 1 1 1v8a1 1 0 0 1-1 1H8a1 1 0 0 1-1-1V8a1 1 0 0 1 1-1Z');
  static const play = KIconData('M8.5 6.6v10.8a.8.8 0 0 0 1.2.7l8.6-5.4a.8.8 0 0 0 0-1.4L9.7 5.9a.8.8 0 0 0-1.2.7Z');
  static const playCircle = KIconData('M12 4a8 8 0 1 1 0 16a8 8 0 1 1 0-16Z M10.5 9.2v5.6l4.3-2.8Z');
  static const pauseCircle = KIconData('M12 4a8 8 0 1 1 0 16a8 8 0 1 1 0-16Z M10.2 9.5v5 M13.8 9.5v5');

  static const halt = KIconData('M9 4h6l5 5v6l-5 5H9l-5-5V9Z M9 12h6');
  static const power = KIconData('M12 4.5v6.5 M7.6 7.4a6.5 6.5 0 1 0 8.8 0');
  static const bolt = KIconData('M13 4L6.5 13h5l-.5 7 6.5-9h-5Z');
  static const block = KIconData('M12 4a8 8 0 1 1 0 16a8 8 0 1 1 0-16Z M6.4 6.4l11.2 11.2');
  static const warning = KIconData('M10.7 5.2a1.5 1.5 0 0 1 2.6 0l6.6 11.6a1.5 1.5 0 0 1-1.3 2.2H5.4a1.5 1.5 0 0 1-1.3-2.2Z M12 10v3.5 M12 16.2v.01');
  static const error = KIconData('M12 4a8 8 0 1 1 0 16a8 8 0 1 1 0-16Z M12 8v4.5 M12 15.8v.01');
  static const info = KIconData('M12 4a8 8 0 1 1 0 16a8 8 0 1 1 0-16Z M12 11v5 M12 8.2v.01');
  static const clock = KIconData('M12 4a8 8 0 1 1 0 16a8 8 0 1 1 0-16Z M12 8v4.3l2.8 1.7');

  static const sparkle = KIconData(
      'M11 5c.5 3.6 2.4 5.5 6 6-3.6.5-5.5 2.4-6 6-.5-3.6-2.4-5.5-6-6 3.6-.5 5.5-2.4 6-6Z M18 3.5v3 M16.5 5h3');
  static const wand = KIconData('M5 19l9.5-9.5 M13 8l3 3 M17.5 3.5v3 M16 5h3 M7.5 4v2 M6.5 5h2 M19 13v2 M18 14h2');
  static const chat = KIconData('M7 5h10a2 2 0 0 1 2 2v7a2 2 0 0 1-2 2h-6l-4.5 3.5V16H7a2 2 0 0 1-2-2V7a2 2 0 0 1 2-2Z');
  static const memory = KIconData('M12 4.5a5.5 5.5 0 0 0-3 10.1V17h6v-2.4A5.5 5.5 0 0 0 12 4.5Z M10 20h4 M12 17v-3.5');
  static const note = KIconData('M5 7h9 M5 11h6 M5 15h3.5 M17.3 9.7a1.5 1.5 0 0 1 2.1 2.1L13.7 17.5l-2.7.6.6-2.7Z');
  static const volume = KIconData('M5 9.5h2.8L11.5 6.5v11l-3.7-3H5Z M15 9.5a3.5 3.5 0 0 1 0 5 M17.5 7a7 7 0 0 1 0 10');
  static const disk = KIconData(
      'M5.5 7c0-1.4 2.9-2.5 6.5-2.5s6.5 1.1 6.5 2.5-2.9 2.5-6.5 2.5S5.5 8.4 5.5 7Z M5.5 7v10c0 1.4 2.9 2.5 6.5 2.5s6.5-1.1 6.5-2.5V7 M5.5 12c0 1.4 2.9 2.5 6.5 2.5s6.5-1.1 6.5-2.5');
  static const palette = KIconData(
      'M12 4.5a7.5 7.5 0 0 0 0 15c.9 0 1.4-.6 1.4-1.3 0-1-.8-1.3-.8-2.2 0-.8.6-1.3 1.4-1.3h1.8A3.7 3.7 0 0 0 19.5 11c0-3.6-3.4-6.5-7.5-6.5Z M8.6 11v.01 M10.8 8v.01 M14.6 8.3v.01');
  static const bell = KIconData('M7 16V11a5 5 0 0 1 10 0v5l1.5 1.5h-13Z M10.5 20h3');
  static const key = KIconData('M8.5 9a3.5 3.5 0 1 1 0 7a3.5 3.5 0 1 1 0-7Z M12 12.5h7.5 M16.5 12.5v2.5 M19 12.5v2');
  static const link = KIconData(
      'M10 7.5l1.3-1.3a3.8 3.8 0 0 1 5.4 5.4L15.5 12.8 M8.5 11.2l-1.3 1.3a3.8 3.8 0 0 0 5.4 5.4l1.3-1.3 M4.5 4.5l15 15');

  static const shield = KIconData('M12 4l6.5 2.5V11c0 4-2.7 7.3-6.5 9-3.8-1.7-6.5-5-6.5-9V6.5Z');
  static const shieldCheck = KIconData('M12 4l6.5 2.5V11c0 4-2.7 7.3-6.5 9-3.8-1.7-6.5-5-6.5-9V6.5Z M9.2 12l2 2 3.6-3.8');
  static const checklist = KIconData(
      'M7 4.5h10a1.5 1.5 0 0 1 1.5 1.5v12a1.5 1.5 0 0 1-1.5 1.5H7A1.5 1.5 0 0 1 5.5 18V6A1.5 1.5 0 0 1 7 4.5Z M9 12.3l2 2 4-4.3');
  static const terminal = KIconData('M6 5h12a2 2 0 0 1 2 2v10a2 2 0 0 1-2 2H6a2 2 0 0 1-2-2V7a2 2 0 0 1 2-2Z M8 10l2.5 2L8 14 M13 14.5h3');
  static const log = KIconData(
      'M7 4h10v16l-1.7-1.2-1.6 1.2-1.7-1.2-1.7 1.2-1.6-1.2L7 20Z M9.75 8.5h4.5 M9.75 11.5h4.5 M9.75 14.5h2.5');
  static const calendar = KIconData('M6.5 6h11a1.5 1.5 0 0 1 1.5 1.5v10a1.5 1.5 0 0 1-1.5 1.5h-11A1.5 1.5 0 0 1 5 17.5v-10A1.5 1.5 0 0 1 6.5 6Z M5 10h14 M9 4v3.5 M15 4v3.5 M12 14v.01');
  static const queue = KIconData('M5.5 7h13 M5.5 12h13 M5.5 17h8');
  static const folder = KIconData('M4.5 8A1.5 1.5 0 0 1 6 6.5h3.5l2 2H18A1.5 1.5 0 0 1 19.5 10v7A1.5 1.5 0 0 1 18 18.5H6A1.5 1.5 0 0 1 4.5 17Z');
  static const cloudUp = KIconData('M7.2 18h10.1a3.4 3.4 0 0 0 .5-6.8A5.3 5.3 0 0 0 8 9.6 4.2 4.2 0 0 0 7.2 18Z M12 16v-4.5 M10 13.3l2-2 2 2');
  static const cloudOff = KIconData('M7.2 18h10.1a3.4 3.4 0 0 0 .5-6.8A5.3 5.3 0 0 0 8 9.6 4.2 4.2 0 0 0 7.2 18Z M4.5 4.5l15 15');

  static const desktop = KIconData('M6 5h12a1.5 1.5 0 0 1 1.5 1.5v8A1.5 1.5 0 0 1 18 16H6a1.5 1.5 0 0 1-1.5-1.5v-8A1.5 1.5 0 0 1 6 5Z M9 19.5h6 M12 16v3.5');
  static const phone = KIconData('M9 3.5h6a1.5 1.5 0 0 1 1.5 1.5v14a1.5 1.5 0 0 1-1.5 1.5H9A1.5 1.5 0 0 1 7.5 19V5A1.5 1.5 0 0 1 9 3.5Z M11 17.5h2');
  static const phoneOff = KIconData('M9 3.5h6a1.5 1.5 0 0 1 1.5 1.5v14a1.5 1.5 0 0 1-1.5 1.5H9A1.5 1.5 0 0 1 7.5 19V5A1.5 1.5 0 0 1 9 3.5Z M10.2 9.7l3.6 3.6 M13.8 9.7l-3.6 3.6');
  static const router = KIconData(
      'M5 13.5h14a1.5 1.5 0 0 1 1.5 1.5v2.5A1.5 1.5 0 0 1 19 19H5a1.5 1.5 0 0 1-1.5-1.5V15A1.5 1.5 0 0 1 5 13.5Z M7 16.25h.01 M10 16.25h.01 M15.5 13.5V9.5 M13.3 7.2a3.1 3.1 0 0 1 4.4 0 M11.2 5.1a6.1 6.1 0 0 1 8.6 0');
  static const network = KIconData('M10 3.5h4v4h-4Z M4 16.5h4v4H4Z M16 16.5h4v4h-4Z M12 7.5v4.5 M6 16.5V14.5a1 1 0 0 1 1-1h10a1 1 0 0 1 1 1v2');
  static const cable = KIconData('M6.5 9l-3 3 3 3 M17.5 9l3 3-3 3 M9 12h.01 M12 12h.01 M15 12h.01');
  static const battery = KIconData('M5 8h11.5A1.5 1.5 0 0 1 18 9.5v5a1.5 1.5 0 0 1-1.5 1.5H5A1.5 1.5 0 0 1 3.5 14.5v-5A1.5 1.5 0 0 1 5 8Z M20.5 10.5v3 M11 9.8L9 12h3l-2 2.2');
  static const broadcast = KIconData('M12 12h.01 M8.8 8.8a4.5 4.5 0 0 0 0 6.4 M15.2 8.8a4.5 4.5 0 0 1 0 6.4 M6 6a8.5 8.5 0 0 0 0 12 M18 6a8.5 8.5 0 0 1 0 12');
  static const scan = KIconData(
      'M4.5 8.5V6A1.5 1.5 0 0 1 6 4.5h2.5 M15.5 4.5H18A1.5 1.5 0 0 1 19.5 6v2.5 M19.5 15.5V18a1.5 1.5 0 0 1-1.5 1.5h-2.5 M8.5 19.5H6A1.5 1.5 0 0 1 4.5 18v-2.5 M7.5 12h9');
  static const frame = KIconData(
      'M4.5 8.5V6A1.5 1.5 0 0 1 6 4.5h2.5 M15.5 4.5H18A1.5 1.5 0 0 1 19.5 6v2.5 M19.5 15.5V18a1.5 1.5 0 0 1-1.5 1.5h-2.5 M8.5 19.5H6A1.5 1.5 0 0 1 4.5 18v-2.5');
  static const qr = KIconData(
      'M5 5h4.5v4.5H5Z M14.5 5H19v4.5h-4.5Z M5 14.5h4.5V19H5Z M14.5 14.5h1.5 M19 14.5v1.5 M14.5 17.5V19h1.5 M19 19v.01 M17.2 17.2v.01');
  static const tree = KIconData('M4.5 4.5h5v4h-5Z M14.5 10h5v4h-5Z M14.5 16h5v4h-5Z M7 8.5v9.5h7.5 M7 12h7.5');

  // 1.1
  static const pin = KIconData('M9.5 4.5h5 M10.5 4.5v5L7.5 13h9l-3-3.5v-5 M12 13v6.5');
  static const archive = KIconData('M4.5 5.5h15v3.5h-15Z M6 9v8.5A1.5 1.5 0 0 0 7.5 19h9a1.5 1.5 0 0 0 1.5-1.5V9 M10 12.5h4');
  static const pencil = KIconData('M15.6 5.4a1.9 1.9 0 0 1 2.7 2.7L8.5 18 5 19l1-3.5Z M13.8 7.2l2.9 2.9');
  static const more = KIconData('M6.5 12h.01 M12 12h.01 M17.5 12h.01');
  static const eye = KIconData('M3.5 12S6.5 6 12 6s8.5 6 8.5 6-3 6-8.5 6S3.5 12 3.5 12Z M12 9.5a2.5 2.5 0 1 1 0 5a2.5 2.5 0 1 1 0-5Z');
  static const incognito = KIconData('M4 11h16 M7 11l1.4-4.6a1.2 1.2 0 0 1 1.5-.8L12 6.3l2.1-.7a1.2 1.2 0 0 1 1.5.8L17 11 M8 17.5a2.5 2.5 0 1 0 0-.01Z M16 17.5a2.5 2.5 0 1 0 0-.01Z M10.5 17h3');
  static const gauge = KIconData('M4.5 16a7.5 7.5 0 1 1 15 0 M12 16l3.5-4.5 M12 16h.01');
  static const remote = KIconData('M9 3.5h6a1.5 1.5 0 0 1 1.5 1.5v14a1.5 1.5 0 0 1-1.5 1.5H9A1.5 1.5 0 0 1 7.5 19V5A1.5 1.5 0 0 1 9 3.5Z M12 7.5a2 2 0 1 1 0 4a2 2 0 1 1 0-4Z M10.5 15h.01 M13.5 15h.01 M10.5 17.5h.01 M13.5 17.5h.01');
  static const compare = KIconData('M5 5.5h5.5v13H5Z M13.5 5.5H19v13h-5.5Z M7 9h1.5 M15.5 9H17');
  static const mic = KIconData('M12 4a2.5 2.5 0 0 1 2.5 2.5v5a2.5 2.5 0 0 1-5 0v-5A2.5 2.5 0 0 1 12 4Z M7 11a5 5 0 0 0 10 0 M12 16v4');
  static const speaker = KIconData('M5 9.5h2.8L11.5 6.5v11l-3.7-3H5Z M15 9.5a3.5 3.5 0 0 1 0 5');
  static const music = KIconData('M9.5 17.5V6.5l9-2v11 M9.5 17.5a2 2 0 1 1-4 0a2 2 0 1 1 4 0Z M18.5 15.5a2 2 0 1 1-4 0a2 2 0 1 1 4 0Z');
  static const clip = KIconData('M9 5h-1.5A1.5 1.5 0 0 0 6 6.5v12A1.5 1.5 0 0 0 7.5 20h9a1.5 1.5 0 0 0 1.5-1.5v-12A1.5 1.5 0 0 0 16.5 5H15 M9.5 3.5h5v3h-5Z');
  static const upload = KIconData('M12 15V5.5 M8 9.5l4-4 4 4 M5.5 18.5h13');
  static const mouse = KIconData('M12 4a5 5 0 0 1 5 5v6a5 5 0 0 1-10 0V9a5 5 0 0 1 5-5Z M12 7.5v3');
  static const lock = KIconData('M7 11h10a1.5 1.5 0 0 1 1.5 1.5v6A1.5 1.5 0 0 1 17 20H7a1.5 1.5 0 0 1-1.5-1.5v-6A1.5 1.5 0 0 1 7 11Z M8.5 11V8a3.5 3.5 0 0 1 7 0v3');
  static const fingerprint = KIconData('M7 9.5a5 5 0 0 1 10 0v2.5 M9.5 18c.8-1.5 1-3.5 1-6a1.5 1.5 0 0 1 3 0c0 2.5-.3 5-1.3 7.3 M7.2 15.5c.2-1 .3-2.2.3-3.5 M16.8 16c.1-.9.2-2 .2-3.5');
  static const sun = KIconData('M12 8.5a3.5 3.5 0 1 1 0 7a3.5 3.5 0 1 1 0-7Z M12 3.5v2 M12 18.5v2 M3.5 12h2 M18.5 12h2 M6 6l1.4 1.4 M16.6 16.6L18 18 M6 18l1.4-1.4 M16.6 7.4L18 6');
  static const moon = KIconData('M18.5 14.2A7 7 0 0 1 9.8 5.5a7 7 0 1 0 8.7 8.7Z');
  static const globe = KIconData('M12 4a8 8 0 1 1 0 16a8 8 0 1 1 0-16Z M4 12h16 M12 4c2.2 2.3 3.3 5 3.3 8s-1.1 5.7-3.3 8c-2.2-2.3-3.3-5-3.3-8s1.1-5.7 3.3-8Z');
  static const car = KIconData('M5 15.5V12l1.8-4.2A1.5 1.5 0 0 1 8.2 7h7.6a1.5 1.5 0 0 1 1.4.8L19 12v3.5a1 1 0 0 1-1 1H6a1 1 0 0 1-1-1Z M5 12h14 M8 14.2h.01 M16 14.2h.01 M7 16.5V18 M17 16.5V18');
  static const share = KIconData('M17 4.5a2 2 0 1 1 0 4a2 2 0 1 1 0-4Z M7 10a2 2 0 1 1 0 4a2 2 0 1 1 0-4Z M17 15.5a2 2 0 1 1 0 4a2 2 0 1 1 0-4Z M8.8 11l6.4-3.5 M8.8 13l6.4 3.5');
  static const image = KIconData('M6 5h12a1.5 1.5 0 0 1 1.5 1.5v11A1.5 1.5 0 0 1 18 19H6a1.5 1.5 0 0 1-1.5-1.5v-11A1.5 1.5 0 0 1 6 5Z M4.5 15.5l4-4 3.5 3.5 2-2 5.5 5 M15 8.5h.01');
  static const update = KIconData('M18.5 12a6.5 6.5 0 1 1-1.9-4.6 M18.5 5v3.5H15 M12 9v4 M12 15.5v.01');
  static const lightbulb = memory;

  // Ventana
  static const winMaximize = KIconData('M6.5 6.5h11v11h-11Z');
  static const winRestore = KIconData('M6.5 9.5h8v8h-8Z M9.5 9.5v-3h8v8h-3');
}

class KIcon extends StatelessWidget {
  const KIcon(this.icon, {super.key, this.size = 20, this.color});
  final KIconData? icon;
  final double size;
  final Color? color;
  @override
  Widget build(BuildContext context) {
    final c = color ?? IconTheme.of(context).color ?? const Color(0xFFA39A92);
    final i = icon;
    // Centrado y con tamaño propio aunque el contenedor imponga otro (como hace Icon de Material).
    return Center(
      widthFactor: 1,
      heightFactor: 1,
      child: SizedBox.square(dimension: size, child: i == null ? null : CustomPaint(painter: _KIconPainter(i.d, c))),
    );
  }
}

final _cache = <String, Path>{};

class _KIconPainter extends CustomPainter {
  _KIconPainter(this.d, this.c);
  final String d;
  final Color c;
  @override
  void paint(Canvas canvas, Size s) {
    final p = _cache.putIfAbsent(d, () => parseSvgPathData(d));
    // Se recorta 1 unidad de margen de la rejilla: el dibujo ocupa más superficie útil.
    final k = s.width / 22;
    canvas.save();
    canvas.scale(k);
    canvas.translate(-1, -1);
    canvas.drawPath(
      p,
      Paint()
        ..color = c
        ..style = PaintingStyle.stroke
        // Trazo fino y elegante, pero nunca por debajo de 1,15 px reales para que se lea.
        ..strokeWidth = math.max(1.6, 1.15 / k)
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..isAntiAlias = true,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_KIconPainter o) => o.d != d || o.c != c;
}
