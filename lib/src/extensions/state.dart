// ignore_for_file: invalid_use_of_protected_member

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

extension StateEx<T extends StatefulWidget> on State<T> {
  void safeSetState(VoidCallback callback) {
    if (mounted) {
      // Проверяем, выполняется ли кадр в данный момент
      if (SchedulerBinding.instance.schedulerPhase == SchedulerPhase.idle ||
          SchedulerBinding.instance.schedulerPhase == SchedulerPhase.postFrameCallbacks) {
        // Если кадр не строится, вызываем setState напрямую
        setState(callback);
        
      } else {
        // Иначе добавляем callback в очередь post-frame
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            setState(callback);
          }
        });
      }
    }
  }
}