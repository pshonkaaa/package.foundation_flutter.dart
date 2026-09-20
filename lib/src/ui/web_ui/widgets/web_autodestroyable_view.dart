import 'dart:async';
import 'dart:ui';
import 'dart:ui_web' as ui_web;

import 'package:web/web.dart' as html;

import 'package:flutter/widgets.dart';

typedef RemoveViewFunction = void Function(int viewId);

class WebAutodestroyableView extends StatefulWidget {
  const WebAutodestroyableView({
    super.key,
    required this.removeView,
    required this.child,
  });

  final RemoveViewFunction removeView;

  final Widget child;

  @override
  State<WebAutodestroyableView> createState() => _State();
}

class _State extends State<WebAutodestroyableView> {
  late FlutterView view;
  late html.Element hostElement;
  late Timer timer;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    
    view = View.of(context);

    print('viewId = ${view.viewId}');

    hostElement = ui_web.views.getHostElement(view.viewId) as html.Element;

    timer = Timer.periodic(Duration(milliseconds: 300), (_) {
      if(!hostElement.isConnected) {
        timer.cancel();
        print('removeView = ${view.viewId}');
        widget.removeView(view.viewId);
      }
    });
  }

  @override
  void dispose() {
    timer.cancel();
    print('WebAutodestroyableView dispose');

    super.dispose();
  }
  
  @override
  Widget build(BuildContext context) {
    return widget.child;
  }
}