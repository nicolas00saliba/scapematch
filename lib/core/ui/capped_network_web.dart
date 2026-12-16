import 'package:flutter/painting.dart';

import 'package:scapematch/core/ui/capped_decode.dart';

/// Na web o decodificador não aceita tamanho alvo. A URL segue [NetworkImage].
NetworkImage cappedNetworkImage(String url, {int maxWidth = photoDecodeCap}) {
  assert(maxWidth > 0);
  return NetworkImage(url);
}
