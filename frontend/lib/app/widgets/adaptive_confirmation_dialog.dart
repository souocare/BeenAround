import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

/// Controls the lifetime of a specific adaptive confirmation dialog.
///
/// The controller does not own authentication or business rules.
/// Its caller decides when the confirmation is no longer valid.
///
/// Dismissing a confirmation removes only its associated dialog route,
/// even when another route is currently above it.
class AdaptiveConfirmationController {
  DialogRoute<bool>? _route;

  /// Whether this controller currently owns an active confirmation.
  bool get isOpen => _route?.isActive ?? false;

  /// Dismisses the associated confirmation without confirming its action.
  ///
  /// Calling this method repeatedly is safe.
  void dismiss() {
    final route = _route;

    if (route == null) {
      return;
    }

    _route = null;

    final navigator = route.navigator;

    if (navigator != null && route.isActive) {
      navigator.removeRoute(route, false);
    }
  }

  void _attach(DialogRoute<bool> route) {
    if (_route != null) {
      throw StateError('The confirmation controller already owns a dialog.');
    }

    _route = route;
  }

  void _detach(DialogRoute<bool> route) {
    if (identical(_route, route)) {
      _route = null;
    }
  }
}

/// Controls the appearance of Cupertino confirmation actions.
///
/// The default preserves conventional confirmation behavior.
enum CupertinoConfirmationStyle { standard, neutralConfirmation }

/// Shows a platform-adaptive confirmation dialog.
///
/// Returns true when the user confirms the action.
/// Returns false when the user cancels or dismisses the dialog.
///
/// An optional controller allows the caller to dismiss this specific
/// confirmation when its owning workflow becomes invalid.
///
/// This is a presentation component and contains no
/// feature-specific business rules.
Future<bool> showAdaptiveConfirmationDialog(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
  required String cancelLabel,
  bool isDestructive = false,
  CupertinoConfirmationStyle cupertinoStyle =
      CupertinoConfirmationStyle.standard,
  Key? dialogKey,
  Key? confirmButtonKey,
  Key? cancelButtonKey,
  AdaptiveConfirmationController? controller,
}) async {
  final platform = Theme.of(context).platform;

  final useCupertino =
      platform == TargetPlatform.iOS || platform == TargetPlatform.macOS;

  final navigator = Navigator.of(context, rootNavigator: true);

  final themes = InheritedTheme.capture(from: context, to: navigator.context);

  late final DialogRoute<bool> route;

  void complete(bool confirmed) {
    // A retained callback must never dismiss an unrelated route.
    if (!route.isActive || !route.isCurrent) {
      return;
    }

    final routeNavigator = route.navigator;

    if (routeNavigator != null) {
      routeNavigator.pop(confirmed);
    }
  }

  route = DialogRoute<bool>(
    context: context,
    themes: themes,
    barrierColor:
        DialogTheme.of(context).barrierColor ??
        Theme.of(context).dialogTheme.barrierColor ??
        Colors.black54,
    builder: (dialogContext) {
      if (useCupertino) {
        final colors = Theme.of(dialogContext).colorScheme;

        final useNeutralConfirmation =
            cupertinoStyle == CupertinoConfirmationStyle.neutralConfirmation &&
            !isDestructive;

        final cancelAction = CupertinoDialogAction(
          key: cancelButtonKey,
          textStyle: useNeutralConfirmation
              ? TextStyle(
                  color: CupertinoDynamicColor.resolve(
                    CupertinoColors.systemRed,
                    dialogContext,
                  ),
                )
              : null,
          onPressed: () => complete(false),
          child: Text(cancelLabel),
        );

        final confirmAction = CupertinoDialogAction(
          key: confirmButtonKey,
          isDestructiveAction: isDestructive,
          textStyle: useNeutralConfirmation
              ? TextStyle(color: colors.onSurface, fontWeight: FontWeight.w600)
              : null,
          onPressed: () => complete(true),
          child: Text(confirmLabel),
        );

        return CupertinoAlertDialog(
          key: dialogKey,
          title: Text(title),
          content: Text(message),
          actions: useNeutralConfirmation
              ? [confirmAction, cancelAction]
              : [cancelAction, confirmAction],
        );
      }

      final colors = Theme.of(dialogContext).colorScheme;

      return AlertDialog(
        key: dialogKey,
        icon: isDestructive
            ? Icon(Icons.warning_amber_rounded, color: colors.error)
            : null,
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            key: cancelButtonKey,
            onPressed: () => complete(false),
            child: Text(cancelLabel),
          ),
          FilledButton(
            key: confirmButtonKey,
            style: isDestructive
                ? FilledButton.styleFrom(
                    backgroundColor: colors.error,
                    foregroundColor: colors.onError,
                  )
                : null,
            onPressed: () => complete(true),
            child: Text(confirmLabel),
          ),
        ],
      );
    },
  );

  controller?._attach(route);

  try {
    final result = await navigator.push<bool>(route);

    return result ?? false;
  } finally {
    controller?._detach(route);
  }
}
