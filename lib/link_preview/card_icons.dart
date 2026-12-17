// Messenger: Symbole der Kartenzeilen (Google Chat `startIcon`).
//
// Karten nennen ihre Symbole als Namen: `knownIcon` von Google Chat
// (GROSSBUCHSTABEN) oder Material-Symbole (`materialIcon.name`). Flutter kann
// Symbole nicht nach Namen laden, darum steht hier eine Liste der üblichen;
// unbekannte Namen bekommen ein neutrales Symbol.

import 'package:material_ui/material_ui.dart';

/// `knownIcon` aus der Google-Chat-API.
const Map<String, IconData> _knownIcons = {
  'AIRPLANE': Icons.flight_outlined,
  'BOOKMARK': Icons.bookmark_outline,
  'BUS': Icons.directions_bus_outlined,
  'CAR': Icons.directions_car_outlined,
  'CLOCK': Icons.schedule_outlined,
  'CONFIRMATION_NUMBER_ICON': Icons.confirmation_number_outlined,
  'DOLLAR': Icons.attach_money,
  'DESCRIPTION': Icons.description_outlined,
  'EMAIL': Icons.email_outlined,
  'EVENT_PERFORMER': Icons.star_outline,
  'EVENT_SEAT': Icons.event_seat_outlined,
  'FLIGHT_ARRIVAL': Icons.flight_land_outlined,
  'FLIGHT_DEPARTURE': Icons.flight_takeoff_outlined,
  'HOTEL': Icons.hotel_outlined,
  'HOTEL_ROOM_TYPE': Icons.bed_outlined,
  'INVITE': Icons.person_add_outlined,
  'MAP_PIN': Icons.place_outlined,
  'MEMBERSHIP': Icons.card_membership_outlined,
  'MULTIPLE_PEOPLE': Icons.group_outlined,
  'OFFER': Icons.local_offer_outlined,
  'PERSON': Icons.person_outline,
  'PHONE': Icons.phone_outlined,
  'RESTAURANT_ICON': Icons.restaurant_outlined,
  'SHOPPING_CART': Icons.shopping_cart_outlined,
  'STAR': Icons.star_outline,
  'STORE': Icons.store_outlined,
  'TICKET': Icons.confirmation_number_outlined,
  'TRAIN': Icons.train_outlined,
  'VIDEO_CAMERA': Icons.videocam_outlined,
  'VIDEO_PLAY': Icons.play_circle_outline,
};

/// Material-Symbole, die Bots und Dienste für Kartenzeilen nehmen.
const Map<String, IconData> _materialIcons = {
  'assignment_ind': Icons.assignment_ind_outlined,
  'attach_file': Icons.attach_file,
  'bookmark': Icons.bookmark_outline,
  'bug_report': Icons.bug_report_outlined,
  'calendar_today': Icons.calendar_today_outlined,
  'call_split': Icons.call_split,
  'chat': Icons.chat_outlined,
  'check_circle': Icons.check_circle_outline,
  'cloud': Icons.cloud_outlined,
  'code': Icons.code,
  'comment': Icons.comment_outlined,
  'confirmation_number': Icons.confirmation_number_outlined,
  'description': Icons.description_outlined,
  'difference': Icons.difference_outlined,
  'dns': Icons.dns_outlined,
  'download': Icons.download_outlined,
  'error': Icons.error_outline,
  'event': Icons.event_outlined,
  'flag': Icons.flag_outlined,
  'folder': Icons.folder_outlined,
  'gpp_good': Icons.gpp_good_outlined,
  'gpp_bad': Icons.gpp_bad_outlined,
  'group': Icons.group_outlined,
  'help': Icons.help_outline,
  'info': Icons.info_outline,
  'inventory': Icons.inventory_2_outlined,
  'inventory_2': Icons.inventory_2_outlined,
  'key': Icons.key_outlined,
  'label': Icons.label_outline,
  'link': Icons.link,
  'lock': Icons.lock_outline,
  'merge': Icons.merge,
  'person': Icons.person_outline,
  'priority_high': Icons.priority_high,
  'radio_button_checked': Icons.radio_button_checked,
  'schedule': Icons.schedule_outlined,
  'sell': Icons.sell_outlined,
  'shield': Icons.shield_outlined,
  'star': Icons.star_outline,
  'storage': Icons.storage_outlined,
  'tag': Icons.tag,
  'task_alt': Icons.task_alt,
  'update': Icons.update,
  'warning': Icons.warning_amber_outlined,
};

/// Das Symbol zu einem Namen aus einer Karte; unbekannte Namen bekommen ein
/// neutrales Symbol, damit die Zeilen bündig bleiben.
IconData cardIcon(String name) =>
    _knownIcons[name] ??
    _materialIcons[name] ??
    _materialIcons[name.toLowerCase()] ??
    Icons.label_outline;
