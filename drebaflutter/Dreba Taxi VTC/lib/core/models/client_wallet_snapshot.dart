/// Solde portefeuille client + montants a regulariser sur la prochaine course.
class ClientWalletSnapshot {
  const ClientWalletSnapshot({
    this.balance = 0.0,
    this.outstandingAmount = 0.0,
  });

  final double balance;
  final double outstandingAmount;
}
