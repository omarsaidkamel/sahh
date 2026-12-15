# Local Linux compatibility patch

Based on hotkey_manager_linux 0.2.0 from pub.dev, MIT licensed.

- Ignore callbacks for keys absent from the registration map.
- Treat unregistering an absent identifier as successful and do not pass an uninitialized key string to keybinder.

This preserves the package API and fixes errors caught by Clang `-Wsometimes-uninitialized`. Other platforms use the original packages. Remove this override when upgrading to an upstream implementation with these fixes.

- Normalize the KP_Space alias emitted for physical Space to regular Space so the documented shortcuts can register.
