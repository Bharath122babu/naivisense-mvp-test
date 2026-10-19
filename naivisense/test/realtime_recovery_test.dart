import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:socket_io_client/socket_io_client.dart' as io;
import 'package:socket_io_client/src/manager.dart';
import 'package:naivisense/data/services/socket_service.dart';
import 'package:naivisense/features/center_head/providers/enrollment_provider.dart';
import 'package:naivisense/features/therapist/providers/therapist_provider.dart';
import 'package:naivisense/providers/socket_event_provider.dart';
import 'package:naivisense/providers/socket_provider.dart';
import 'package:naivisense/data/services/resource_cache.dart';

class FakeSocket extends io.Socket {
  FakeSocket(Map<String, dynamic> options)
    : super(
        Manager(
          uri: 'http://synthetic.invalid',
          options: {'autoConnect': false},
        ),
        '/',
        options,
      );

  final List<String> emitted = [];
  final Map<String, dynamic Function(dynamic)> retained = {};

  @override
  Function() on(String event, dynamic Function(dynamic) handler) {
    retained[event] = handler;
    return super.on(event, handler);
  }

  @override
  io.Socket connect() => this;

  @override
  io.Socket disconnect() {
    connected = false;
    emitReserved('disconnect', 'synthetic');
    return this;
  }

  @override
  void dispose() {}

  @override
  void emit(String event, [dynamic data]) => emitted.add(event);

  void restoreConnection() {
    connected = true;
    emitReserved('connect');
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'listeners survive first handshake failure and resync on reconnect',
    () async {
      late FakeSocket transport;
      final service = SocketService.forTesting(
        socketFactory: (_, options) {
          transport = FakeSocket(options);
          return transport;
        },
      );
      var refreshes = 0;
      var changes = 0;
      service.on('connectionRestored', (_) => refreshes++);
      service.on('dataChanged', (_) => changes++);
      final handshake = service.connect(
        baseUrl: 'http://synthetic.invalid',
        token: 'synthetic',
        userId: 'one',
      );
      final failed = expectLater(handshake, throwsA('offline'));
      transport.emitReserved('connect_error', 'offline');
      await failed;
      transport.restoreConnection();
      transport.emitEvent(['dataChanged', {}]);
      expect(refreshes, 1);
      expect(changes, 1);
      transport.disconnect();
      transport.restoreConnection();
      expect(refreshes, 2);
      expect(transport.emitted.where((e) => e == 'joinRoom').length, 2);
      service.removeAllListeners();
      transport.disconnect();
      transport.restoreConnection();
      expect(service.isConnected, isTrue);
      expect(refreshes, 2);
      service.disconnect();
    },
  );

  test('superseded socket callbacks cannot update the new account', () async {
    final sockets = <FakeSocket>[];
    final service = SocketService.forTesting(
      socketFactory: (_, options) {
        final socket = FakeSocket(options);
        sockets.add(socket);
        return socket;
      },
    );
    var changes = 0;
    service.on('dataChanged', (_) => changes++);
    var handshake = service.connect(
      baseUrl: 'http://synthetic.invalid',
      token: 'first',
      userId: 'one',
    );
    sockets.first.restoreConnection();
    await handshake;
    final oldCallback = sockets.first.retained['dataChanged']!;
    handshake = service.connect(
      baseUrl: 'http://synthetic.invalid',
      token: 'second',
      userId: 'two',
    );
    sockets.last.restoreConnection();
    await handshake;
    // An older auth handshake completing its storage check must not tear
    // down the new account's already authenticated connection.
    service.disconnectIfSession(token: 'first', userId: 'one');
    expect(service.isConnected, isTrue);
    oldCallback({});
    expect(changes, 0);
    sockets.last.emitEvent(['dataChanged', {}]);
    expect(changes, 1);
    service.disconnect();
  });

  test(
    'remote changes refresh cached appointments and preserve active edits',
    () async {
      late FakeSocket transport;
      final service = SocketService.forTesting(
        socketFactory: (_, options) {
          transport = FakeSocket(options);
          return transport;
        },
      );
      var reads = 0;
      final container = ProviderContainer(
        overrides: [
          socketServiceProvider.overrideWithValue(service),
          therapistSessionsProvider.overrideWith((ref) async {
            return resourceRead(
              ref,
              resource: 'sessions',
              load: () async {
                reads++;
                return [];
              },
            );
          }),
        ],
      );
      addTearDown(container.dispose);
      final subscription = container.listen(
        therapistSessionsProvider,
        (_, _) {},
      );
      addTearDown(subscription.close);
      container.read(socketEventHandlerProvider).initialize();
      final handshake = service.connect(
        baseUrl: 'http://synthetic.invalid',
        token: 'synthetic',
        userId: 'one',
      );
      transport.restoreConnection();
      await handshake;
      await container.read(therapistSessionsProvider.future);
      await Future<void>.delayed(const Duration(milliseconds: 550));
      final initialReads = reads;
      final editor = container.read(enrollmentProvider.notifier);
      final event = {
        'resource': 'sessions',
        'childId': 'one',
        'centerId': 'centre',
        'revision': 1,
      };
      transport.emitEvent(['dataChanged', event]);
      for (var i = 0; i < 8; i++) {
        transport.emitEvent(['dataChanged', event]);
      }
      expect(reads, initialReads);
      await Future<void>.delayed(const Duration(milliseconds: 550));
      await container.read(therapistSessionsProvider.future);
      expect(reads, initialReads + 1);
      expect(
        identical(editor, container.read(enrollmentProvider.notifier)),
        isTrue,
      );
      transport.disconnect();
      transport.restoreConnection();
      await Future<void>.delayed(const Duration(milliseconds: 550));
      await container.read(therapistSessionsProvider.future);
      expect(reads, initialReads + 2);
      container.read(socketEventHandlerProvider).dispose();
      service.disconnect();
    },
  );
}
