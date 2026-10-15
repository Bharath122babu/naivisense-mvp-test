String videoMimeType(String? filename) =>
    switch (filename?.toLowerCase().split('.').last) {
      'webm' => 'video/webm',
      'mov' => 'video/quicktime',
      _ => 'video/mp4',
    };
