import 'package:flutter/foundation.dart';
import 'package:flutter_gpu/gpu.dart';

/// Android draws through OpenGL when it has no usable Vulkan. Only OpenGL cannot draw into smaller mip levels,
/// and Flutter offers no direct way to ask. Valid once the scene engine has started.
bool get androidOpenGl =>
    defaultTargetPlatform == TargetPlatform.android && !gpuContext.doesSupportFramebufferRenderMipmap;
