import 'dart:async';
import 'dart:ui';
import 'dart:ui_web' as ui_web;
import 'dart:js_interop';
import 'dart:js_util';

import 'package:flutter/rendering.dart';
import 'package:web/web.dart' as html;

import 'package:flutter/widgets.dart';

typedef OnChangeFocus = void Function(bool hasFocus);
typedef FocusDeterminant = bool Function(Offset position, BoxHitTestResult result);
typedef _OnHitTest = void Function(Offset position, BoxHitTestResult result);

// TODO do hit-test instead of current way
class WebDomMouseEventsConnector extends StatefulWidget {
  const WebDomMouseEventsConnector({
    // required this.domElement,
    this.onChangeFocus,
    this.focusDeterminant = defaultFocusDeterminant,
    required this.child,
  });

  // final html.HTMLElement domElement;
  final OnChangeFocus? onChangeFocus;
  final FocusDeterminant focusDeterminant;
  final Widget child;


  static const bool _kDebugPrintHitTestResult = false;

  static int _lastPrintTime = 0;
  static const int _PRINT_INTERVAL = 300;

  static bool defaultFocusDeterminant(Offset position, BoxHitTestResult result) {
    // html.console.log('Box hit; (x = ${position.dx}, y = ${position.dy}); length = ${result.path.length}'.toJS);

    bool hasFocus = false;

    if(_kDebugPrintHitTestResult) {
      final now = DateTime.timestamp().millisecondsSinceEpoch;

      if(now - _lastPrintTime > _PRINT_INTERVAL) {
        _lastPrintTime = now;
        print('result.path = ${result.path.length}');
        html.console.log(result.path.toList() as JSAny);
      }
    }

    hasFocus = result.path.isNotEmpty;

    return hasFocus;

    // // int totalListeners = 0;

    // if(result.path.isNotEmpty) {
    //   totalListeners = result.path.map((e) => e.target).toList().reversed.skipWhile((e) => e is! _CustomRenderPointerListener).whereType<RenderPointerListener>().length;
    //   print('hitTest = ${result.path.length}');
    //   print('amount = $totalListeners');
    //   html.window.console.log(result.path.toList());
    //   // value = totalListeners - widget.skipListeners > 0;
    //   hasFocus = true;
    // }
  }

  @override
  State<WebDomMouseEventsConnector> createState() => _State();
}

void printMessage(
  String message, {
    List<dynamic>? args,
    String color = '9e9e9e', // 036ce7
    String background = '222',
}) {
  callMethod(html.console, 'log', [
    '%c $message',
    'background: #$background; color: #$color',
    ...(args ?? []),
  ]);
}

void defaultMessage(
  String message, [
    List<dynamic>? args,
]) {
  printMessage(
    message,
    args: args,
  );
}

void flutterMessage(
  String message, [
    List<dynamic>? args,
]) {
  printMessage(
    message,
    args: args,
    color: '036ce7',
  );
}

void userMessage(
  String message, [
    List<dynamic>? args,
]) {
  printMessage(
    message,
    args: args,
    color: '3f51b5',
  );
}

class _State extends State<WebDomMouseEventsConnector> {
  bool hasFocus = false;
  bool pointerEventsEnabled = true;

  late final FlutterView view;
  late final html.HTMLElement hostElement;
  late final html.Element parentElement;
  late final html.Element childElement; // this[_globalTarget]
  late final JSFunction jsPointerMove;

  late int pointerId;

  /// Анти-рекурсия
  bool isRedirectingEvent = false;

  @override
  void initState() {
    super.initState();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    view = View.of(context);
    hostElement = ui_web.views.getHostElement(view.viewId) as html.HTMLElement;

    parentElement = hostElement.parentElement!;
    childElement = hostElement.children.item(0)!;

    jsPointerMove = allowInterop(_pointermove) as JSFunction;

    parentElement.addEventListener('pointermove', jsPointerMove);


    // childElement.addEventListener('pointermove', allowInterop((html.PointerEvent event) {
    //   flutterMessage(
    //     'flutter.move ',
    //     [event],
    //   );

    // }) as JSFunction);


    // childElement.addEventListener('pointerleave', allowInterop((html.PointerEvent event) {
    //   flutterMessage(
    //     'flutter.leave ',
    //     [event],
    //   );

    // }) as JSFunction);
  }

  void _pointermove(html.PointerEvent event) {
    if(isRedirectingEvent) {
      // userMessage(
      //   '    -> emulated.move',
      //   [event],
      // );
      return;
    }

    pointerId = event.pointerId;

    if(hasFocus) {
      return;
    }

    // Получаем координаты курсора относительно окна
    final mouseX = getProperty<double>(event, 'clientX').toInt();
    final mouseY = getProperty<double>(event, 'clientY').toInt();

    // Получаем размеры и позицию внутреннего div
    final rect = hostElement.getBoundingClientRect();
    final divLeft = rect.left;
    final divRight = rect.left + rect.width;
    final divTop = rect.top;
    final divBottom = rect.top + rect.height;

    // Проверяем, находится ли курсор в пределах внутреннего div,
    // и перенаправляем Event
    if (mouseX >= divLeft && mouseX <= divRight && mouseY >= divTop && mouseY <= divBottom) {

      /// Анти-рекурсия
      isRedirectingEvent = true;

      // defaultMessage('_setPointerEvents true');

      _setPointerEvents(true);

      // defaultMessage('dispatchEvent');

      final newEvent = html.PointerEvent('pointermove', html.PointerEventInit(
        clientX: mouseX,
        clientY: mouseY,
        bubbles: true,
        cancelable: true,
        pointerId: pointerId,
        pointerType: 'mouse',
        view: event.view,
      ));

      // userMessage(
      //   'script.move ',
      //   [newEvent],
      // );

      childElement.dispatchEvent(newEvent);

      // defaultMessage('_updatePointerEvents');

      _updateFocus();

      // defaultMessage('          ');
      // defaultMessage('           ');
      // defaultMessage('            ');

      isRedirectingEvent = false;
    }
  }

  @override
  void dispose() {
    parentElement.removeEventListener('pointermove', jsPointerMove);
    
    super.dispose();
  }

  void _updateFocus() {
    if(!hasFocus) {
      // Микротаск - потому что мы находимся в следующем стеке:
      // - JS Event -> ui_web -> Flutter Mouse Processor -> Flutter Widget Tree
      // И без микротаска получится что мы еще не вышли из Widget Tree а уже обрабатываем новый Mouse Event,
      // Поскольку после вызова element.dispatchEvent(), сразу начинается выполнение всех обработчиков в том же стеке
      // В итоге получится такое
      // - JS Event -> ui_web -> Flutter Mouse Processor -> Flutter Widget Tree -> element.dispatchEvent() ->
      // -> JS Event -> ui_web -> Flutter Mouse Processor (движок флаттера выкидывает ошибку)
      scheduleMicrotask(() {
        final newEvent = html.PointerEvent('pointerleave', html.PointerEventInit(
          clientX: -1,
          clientY: -1,
          button: -1,
          pointerId: pointerId,
          pointerType: 'mouse',
          //relatedTarget for focus event
          view: html.window,
        ));

        // userMessage(
        //   'script.leave ',
        //   [newEvent],
        // );

        // Посылаем pointerleave, для правильной работы движка
        childElement.dispatchEvent(newEvent);
      });
    }

    _setPointerEvents(hasFocus);
  }

  void _setPointerEvents(bool enabled) {
    pointerEventsEnabled = enabled;
    hostElement.style.pointerEvents = pointerEventsEnabled ? 'auto' : 'none';
  }

  // double? posX, posY;
  
  @override
  Widget build(BuildContext context) {
    return _CustomListener(
      onHitTest: (position, result) {
        // if(posX == null) {
        //   posX = position.dx;
        //   posY = position.dx;
        // } else {
        //   if(posX != position.dx && posY != position.dy) {
        //     flutterMessage('Box hit; (x = ${position.dx}, y = ${position.dy}); length = ${result.path.length}');

        //     posX = posY;
        //     posY = position.dx;
        //   }
        // }

        final value = widget.focusDeterminant(position, result);
        if(value != hasFocus) {
          hasFocus = value;

          if(widget.onChangeFocus != null) {
            widget.onChangeFocus!(hasFocus);
          }

          // flutterMessage('onChangeFocus $hasFocus');

          _updateFocus();
        }
      },
      child: widget.child,
    );
  }
}

class _CustomListener extends SingleChildRenderObjectWidget {
  const _CustomListener({
    required this.onHitTest,
    super.child,
  });

  final _OnHitTest onHitTest;

  @override
  _CustomRenderPointerListener createRenderObject(BuildContext context) {
    return _CustomRenderPointerListener(
      onHitTest: onHitTest,
    );
  }

  @override
  void updateRenderObject(BuildContext context, _CustomRenderPointerListener renderObject) {
    renderObject;
  }

  @override
  void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    super.debugFillProperties(properties);
  }
}


class _CustomRenderPointerListener extends RenderProxyBoxWithHitTestBehavior {
  _CustomRenderPointerListener({
    required this.onHitTest,
  });

  final _OnHitTest onHitTest;

  @override
  Size computeSizeForNoChild(BoxConstraints constraints) {
    return constraints.biggest;
  }

  @override
  bool hitTest(
    BoxHitTestResult result, {
      required Offset position,
  }) {
    final out = super.hitTest(
      result,
      position: position,
    );

    onHitTest(position, result);

    return out;
  }

  @override
  void handleEvent(PointerEvent event, HitTestEntry entry) {
    // print('handleEvent');
    // html.window.console.log(event);
    // html.window.console.log(entry);
    assert(debugHandleEvent(event, entry));
  }

  @override
  void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    super.debugFillProperties(properties);
  }
}