import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/widgets.dart' show IconData;

/// Every icon used by the redesigned UI. Pages never reference an icon set
/// directly, so the whole look can be swapped here.
abstract final class AppIcons {
  // Navigation
  static const IconData home = CupertinoIcons.house;
  static const IconData homeFill = CupertinoIcons.house_fill;
  static const IconData library = CupertinoIcons.rectangle_stack;
  static const IconData libraryFill = CupertinoIcons.rectangle_stack_fill;
  static const IconData discover = CupertinoIcons.compass;
  static const IconData discoverFill = CupertinoIcons.compass_fill;
  static const IconData person = CupertinoIcons.person_crop_circle;
  static const IconData personFill = CupertinoIcons.person_crop_circle_fill;
  static const IconData back = CupertinoIcons.chevron_back;
  static const IconData chevronLeft = CupertinoIcons.chevron_left;
  static const IconData chevronRight = CupertinoIcons.chevron_right;
  static const IconData chevronDown = CupertinoIcons.chevron_down;
  static const IconData upDown = CupertinoIcons.chevron_up_chevron_down;

  // Actions
  static const IconData search = CupertinoIcons.search;
  static const IconData close = CupertinoIcons.xmark;
  static const IconData clear = CupertinoIcons.xmark_circle_fill;
  static const IconData check = CupertinoIcons.checkmark_alt;
  static const IconData checkCircle = CupertinoIcons.checkmark_circle_fill;
  static const IconData circle = CupertinoIcons.circle;
  static const IconData radioOn = CupertinoIcons.largecircle_fill_circle;
  static const IconData add = CupertinoIcons.add;
  static const IconData share = CupertinoIcons.share;
  static const IconData more = CupertinoIcons.ellipsis;
  static const IconData refresh = CupertinoIcons.arrow_clockwise;
  static const IconData reset = CupertinoIcons.arrow_counterclockwise;
  static const IconData sync = CupertinoIcons.arrow_2_circlepath;
  static const IconData delete = CupertinoIcons.trash;
  static const IconData clean = CupertinoIcons.sparkles;
  static const IconData openExternal = CupertinoIcons.arrow_up_right_square;
  static const IconData login = CupertinoIcons.square_arrow_right;
  static const IconData personAdd = CupertinoIcons.person_add;

  // Media
  static const IconData play = CupertinoIcons.play_fill;
  static const IconData pause = CupertinoIcons.pause_fill;
  static const IconData playCircle = CupertinoIcons.play_circle;
  static const IconData playCircleFill = CupertinoIcons.play_circle_fill;
  static const IconData next = CupertinoIcons.forward_end_fill;
  static const IconData previous = CupertinoIcons.backward_end_fill;
  static const IconData seekBack = CupertinoIcons.gobackward;
  static const IconData seekForward = CupertinoIcons.goforward;
  static const IconData queue = CupertinoIcons.list_bullet;
  static const IconData speed = CupertinoIcons.speedometer;
  static const IconData captions = CupertinoIcons.captions_bubble;
  static const IconData audio = CupertinoIcons.waveform;
  static const IconData unlock = CupertinoIcons.lock_open;
  static const IconData rotate = CupertinoIcons.rotate_right;
  static const IconData fit = CupertinoIcons.rectangle_expand_vertical;
  static const IconData repeat = CupertinoIcons.repeat;
  static const IconData pip = CupertinoIcons.rectangle_on_rectangle;
  static const IconData volume = CupertinoIcons.speaker_2_fill;
  static const IconData mute = CupertinoIcons.speaker_slash_fill;
  static const IconData brightness = CupertinoIcons.sun_max_fill;
  static const IconData minus = CupertinoIcons.minus;
  static const IconData film = CupertinoIcons.film;
  static const IconData tv = CupertinoIcons.tv;
  static const IconData folder = CupertinoIcons.folder;
  static const IconData folderOpen = CupertinoIcons.folder_open;
  static const IconData link = CupertinoIcons.link;
  static const IconData star = CupertinoIcons.star_fill;
  static const IconData history = CupertinoIcons.clock;
  static const IconData bookmark = CupertinoIcons.bookmark;
  static const IconData download = CupertinoIcons.arrow_down_circle;
  static const IconData downloadFill = CupertinoIcons.arrow_down_circle_fill;

  // Status
  static const IconData info = CupertinoIcons.info_circle;
  static const IconData infoFill = CupertinoIcons.info_circle_fill;
  static const IconData error = CupertinoIcons.exclamationmark_circle;
  static const IconData offline = CupertinoIcons.wifi_slash;
  static const IconData wifi = CupertinoIcons.wifi;
  static const IconData cloudOff = CupertinoIcons.cloud;
  static const IconData brokenImage = CupertinoIcons.photo;
  static const IconData incognito = CupertinoIcons.eye_slash;
  static const IconData eye = CupertinoIcons.eye;
  static const IconData mail = CupertinoIcons.mail;
  static const IconData lock = CupertinoIcons.lock;

  // Settings
  static const IconData settings = CupertinoIcons.gear;
  static const IconData palette = CupertinoIcons.paintbrush;
  static const IconData paletteFill = CupertinoIcons.paintbrush_fill;
  static const IconData shield = CupertinoIcons.shield;
  static const IconData shieldFill = CupertinoIcons.shield_fill;
  static const IconData storage = CupertinoIcons.tray_full;
  static const IconData storageFill = CupertinoIcons.tray_full_fill;
  static const IconData tune = CupertinoIcons.slider_horizontal_3;
  static const IconData moon = CupertinoIcons.moon;
  static const IconData sun = CupertinoIcons.sun_max;
  static const IconData text = CupertinoIcons.textformat;
  static const IconData textSize = CupertinoIcons.textformat_size;
  static const IconData motion = CupertinoIcons.wand_rays;
  static const IconData glass = CupertinoIcons.drop;
  static const IconData rotateLock = CupertinoIcons.lock_rotation;
  static const IconData bell = CupertinoIcons.bell;
  static const IconData quality = CupertinoIcons.tv_circle;
  static const IconData language = CupertinoIcons.globe;
  static const IconData timer = CupertinoIcons.timer;
  static const IconData server = CupertinoIcons.cloud;
  static const IconData block = CupertinoIcons.nosign;
  static const IconData split = CupertinoIcons.arrow_branch;
  static const IconData phone = CupertinoIcons.device_phone_portrait;
  static const IconData update = CupertinoIcons.cloud_download;
  static const IconData code = CupertinoIcons.chevron_left_slash_chevron_right;
  static const IconData bug = CupertinoIcons.ant;
  static const IconData document = CupertinoIcons.doc_text;
}
