class SetAdapter<S> {
  final double Function(S set) setSMV;
  final double Function(S set) setMC;

  const SetAdapter({required this.setSMV, required this.setMC});
}
