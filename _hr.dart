import 'dart:io';
import 'dart:convert';
import 'dart:async';
void main() async {
  final ws = await WebSocket.connect('ws://127.0.0.1:50766/QrcSJZhdan0=/ws');
  final c = Completer<void>();
  ws.listen((d) { final j = jsonDecode(d as String); if (j['id']=='2' && !c.isCompleted) c.complete(); });
  ws.add(jsonEncode({'jsonrpc':'2.0','id':'1','method':'streamListen','params':{'streamId':'Service'}}));
  await Future.delayed(const Duration(milliseconds: 300));
  ws.add(jsonEncode({'jsonrpc':'2.0','id':'2','method':'Editor.hotRestart','params':{}}));
  await c.future.timeout(const Duration(seconds: 10), onTimeout: () {});
  await ws.close();
  print('done'); // ignore: avoid_print
}
