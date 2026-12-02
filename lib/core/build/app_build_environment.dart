enum AppBuildEnvironment {
  canary,
  beta,
  stable;

  String get desktopDisplayName => switch (this) {
    AppBuildEnvironment.stable => 'echowire',
    AppBuildEnvironment.beta => 'echowire Beta',
    AppBuildEnvironment.canary => 'echowire Canary',
  };
}
