This page is about the server itself: whether it answers, what it is busy with, and how it is set up. A player app rarely needs more than the first two sections. The rest is for apps that help someone run their server, and most of it works only for the owner.

## Checking that the server answers

```dart
if (!await plex.server.ping()) {
  showError('The server does not answer');
}
```

`ping` does not need a token, so it tells you about the server and not about the user. It is `false` too when some other service answers at that address. If it returns `true` and your other calls still fail, the token is the thing to look at.

<picture><img src="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/ping.svg" width="100%" alt="server.ping() sends GET /identity and has three outcomes: true when the server answered, false when it is unreachable, timed out or gave another answer, and an exception when the call was cancelled or the client is not connected yet."></picture>

To find out why a server does not answer, call `identity()` instead. It sends the same request and throws the error. When it works, it gives you the version of the server and its `machineIdentifier`, an id that stays the same when the server is renamed.

## Reading what the server is and can do

```dart
final info = await plex.server.info();

print('${info.friendlyName}, version ${info.version}');
if (info.transcoderAudio) showQualityChoice();
```

`friendlyName` is the name that the owner gave to the server. The other fields say what you can offer in your app. `transcoderAudio`, for example, tells you whether the server can convert music to a lower quality. The [PlexServerInfo](https://pub.dev/documentation/dart_plex/latest/dart_plex/PlexServerInfo-class.html) reference lists them all.

## Following the work in the background

A server is often busy with something, such as scanning a library. `activities.list()` returns what is running now, with its progress:

```dart
for (final activity in await plex.activities.list()) {
  print('${activity.title}: ${activity.progress ?? 0}%');
  if (activity.cancellable && await userWantsToStop(activity)) {
    await plex.activities.cancel(activityId: activity.uuid);
  }
}
```

If you want to show the progress as it changes, do not call this in a loop. The server sends the same information as events, which [Events and downloads](https://pub.dev/documentation/dart_plex/latest/topics/Events%20and%20downloads-topic.html) describes.

### Maintenance tasks

The server also has a list of regular jobs, such as backing up its database. Plex calls them butler tasks. They run in the hours set aside for maintenance, but the owner can start one at any time by its name:

```dart
final tasks = await plex.butler.tasks();
for (final task in tasks) {
  print('${task.title ?? task.name}, every ${task.intervalDays} days');
}

await plex.butler.start(butlerTask: 'BackupDatabase');
```

`stop` interrupts one, and `startAll` and `stopAll` act on the whole list.

<picture><img src="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/jobs.svg" width="100%" alt="Two answers. activities.list() has one activity, Scanning Music, at 40 on a scale from 0 to 100, of type library.update.section and not cancellable. butler.tasks() has BackupDatabase every 3 days, enabled, and AutomaticUpdates every day, not enabled."></picture>

## Reading and changing settings

The settings of the server are a list of names and values. Only the owner can read and change them:

```dart
final name = await plex.preferences.byId(id: 'FriendlyName');
print('Now called ${name?.value}');

await plex.preferences.set({'FriendlyName': 'Living room'});
```

`preferences.all()` returns every setting with its label, type and default value, and `set` can change several at once.

### Building a settings screen

From Plex Media Server 1.43.6 there is a second list, `preferences.settings()`, made for a screen. It adds the category of each setting, the values that it accepts and whether it needs a Plex Pass. An older server answers with a "not found" error, so you can fall back to `all()`:

```dart
Future<List<PlexSetting>> loadSettings() async {
  try {
    return await plex.preferences.settings();
  } on PlexException catch (e) {
    if (!e.isNotFound) rethrow;
    return plex.preferences.all();
  }
}
```

`settingsScreen()` adds the names of the groups and categories, in the order in which to draw them, and `setting()` reads one again. Save the changes with `updateSettings`, which makes all of them or none:

```dart
try {
  await plex.preferences.updateSettings({
    'FriendlyName': 'Living room',
    'ButlerSchedule': {'start': 2 * 3600, 'end': 5 * 3600},
  });
} on PlexException catch (e) {
  showError('Nothing was changed: ${e.body}'); // says which one, and why
}
```

In this list a setting that nobody has touched has no `value`, so show its `defaultValue`. Three settings have another name here than in `all()`. Pass these names to `updateSettings`, and the older ones to `set`:

<picture><img src="https://raw.githubusercontent.com/ales-drnz/dart_plex/main/imgs/figures/prefs.svg" width="100%" alt="Three settings have one name in settings() and updateSettings(), and others in all() and set(): ButlerSchedule is ButlerStartHour and ButlerEndHour, loggingLevel is logDebug and LogVerbose, ScheduledLibraryUpdateInterval has a second name to turn it off."></picture>

## Checking access from outside

When the owner says that the server cannot be reached away from home, `myPlexStatus()` shows how the server itself sees it:

```dart
final status = await plex.server.myPlexStatus();
print('Signed in to plex.tv: ${status.signInState}');
print('Remote access: ${status.mappingState} ${status.mappingError ?? ''}');
```

After a change, the server needs a moment to test the connection. While `reachabilityPending` is `true` the result is not final, so ask again a little later. Servers older than 1.43.6 leave it `null`.

If the server is not signed in at all, `server.claim()` connects it to the account that a claim token belongs to, and `server.unclaim()` signs it out. After signing out, the server accepts the owner only from its own network, so ask before you call it.

## Other calls for the owner

| To do this | Use |
| :--- | :--- |
| See which files the server is converting in the background | `server.backgroundTasks()` |
| Give a cast device a token that lasts up to 48 hours | `server.transientToken()` |
| Look for an update of the server and install it | `updater.check()`, `updater.status()`, `updater.apply()` |
| See the users and the devices that have used the server | `server.accounts()`, `server.knownDevices()` |
| Let the user choose a folder of the server | `server.browse()` |
| Choose where the information about films and music comes from | `providers.metadataProviders()`, `metadataGroups()` |
| Save the databases or the logs of the server as a ZIP file | `server.diagnosticsDatabasesUrl()`, `diagnosticsLogsUrl()` |
| Write a line in the server's log | `log.writeMessage()` |
| See, add or remove the sources of content of the server | `providers.list()`, `add()`, `delete()` |

`updater.apply(tonight: true)` waits for the hours in which the server does its maintenance, so nobody is interrupted. The reference pages of [PlexUpdaterApi](https://pub.dev/documentation/dart_plex/latest/dart_plex/PlexUpdaterApi-class.html), [PlexLogApi](https://pub.dev/documentation/dart_plex/latest/dart_plex/PlexLogApi-class.html), [PlexProvidersApi](https://pub.dev/documentation/dart_plex/latest/dart_plex/PlexProvidersApi-class.html) and [PlexServerApi](https://pub.dev/documentation/dart_plex/latest/dart_plex/PlexServerApi-class.html) have the details.
