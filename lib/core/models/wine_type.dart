enum WineType {
  red('Red'),
  white('White'),
  rose('Rose'),
  sparkling('Sparkling'),
  fortified('Fortified'),
  dessert('Dessert'),
  other('Other');

  const WineType(this.label);

  final String label;
  String get korean => switch (this) {
        red => '레드',
        white => '화이트',
        rose => '로제',
        sparkling => '스파클링',
        fortified => '주정강화',
        dessert => '디저트',
        other => '기타'
      };
}
