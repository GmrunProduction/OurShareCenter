import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/supabase/supabase_provider.dart';
import '../domain/channel_model.dart';

final channelRepositoryProvider = Provider<ChannelRepository>((ref) {
  return ChannelRepository(ref.watch(supabaseClientProvider));
});

final channelsProvider = FutureProvider<List<ChannelModel>>((ref) async {
  return ref.watch(channelRepositoryProvider).fetchChannels();
});

class SelectedChannelIdNotifier extends Notifier<String?> {
  @override
  String? build() => null; // null = รวมทั้งหมด

  void select(String? channelId) => state = channelId;
}

final selectedChannelIdProvider =
    NotifierProvider<SelectedChannelIdNotifier, String?>(
      SelectedChannelIdNotifier.new,
    );

class ChannelRepository {
  final SupabaseClient _client;

  ChannelRepository(this._client);

  Future<List<ChannelModel>> fetchChannels() async {
    final data = await _client
        .from('channels')
        .select()
        .order('sort_order', ascending: true);

    return (data as List)
        .map((item) => ChannelModel.fromMap(item as Map<String, dynamic>))
        .toList();
  }
}
