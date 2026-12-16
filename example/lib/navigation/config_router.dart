import 'package:flutter/material.dart';
import 'package:page_transition/page_transition.dart';

/// Application router helper using `page_transition` animations.
class ConfigRouter {
  const ConfigRouter._();

  static Future<T?> pushPageAnimation<T>(BuildContext context, Widget page) {
    return Navigator.push<T>(
      context,
      PageTransition<T>(
        type: PageTransitionType.rightToLeft,
        isIos: true,
        reverseType: PageTransitionType.fade,
        child: page,
      ),
    );
  }

  static Future<T?> pushPageAndRemoveUntilAnimation<T>(
    BuildContext context,
    Widget page,
  ) {
    return Navigator.pushAndRemoveUntil<T>(
      context,
      PageTransition<T>(
        type: PageTransitionType.fade,
        isIos: true,
        reverseType: PageTransitionType.fade,
        child: page,
      ),
      (Route<dynamic> route) => false,
    );
  }

  static Future<T?> pushPageDialog<T>(BuildContext context, Widget page) {
    return Navigator.push<T>(
      context,
      MaterialPageRoute<T>(
        builder: (BuildContext context) => page,
        fullscreenDialog: true,
      ),
    );
  }
}
