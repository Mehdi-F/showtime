import 'dart:math';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:showtime/recap/ticket_pile.dart';

void main() {
  for (final size in const [Size(360, 640), Size(393, 851), Size(520, 900)]) {
    for (final films in [1, 4, 12, 34, 250]) {
      test('$films films on ${size.width.round()}x${size.height.round()}', () {
        final pile = TicketPile(size: size, films: films);
        pile.moveTo(pile.lastDrop + 3);
        expect(pile.tickets, hasLength(min(films, TicketPile.maxTickets)));
        expect(pile.filmsAt(pile.lastDrop + 3), films);
        expect(pile.filmsAt(0), 0);

        // Tickets rest on each other and inside the screen, not through.
        expect(pile.deepestOverlap, lessThan(4));
        for (final t in pile.tickets) {
          expect(t.x, inInclusiveRange(0, size.width));
          expect(t.y, inInclusiveRange(0, size.height));
        }

        for (final t in pile.tickets) {
          expect(cos(t.angle + (pile.isTurned(t) ? pi : 0)), greaterThan(-.35), reason: 'upside down');
        }

        // The pile stays out of the way of the figure at the top…
        expect(pile.tickets.map((t) => t.y).reduce(min), greaterThan(size.height * .28));

        // …and leaves no hole at the bottom: tickets lie all along the floor.
        if (films >= 12) {
          for (var i = 0; i < 8; i++) {
            final x = (i + .5) * size.width / 8;
            final covered = pile.tickets.any((t) {
              final halfWidth = (cos(t.angle).abs() * pile.ticketWidth + sin(t.angle).abs() * pile.ticketHeight) / 2;
              return (t.x - x).abs() < halfWidth && t.y > size.height - pile.ticketWidth;
            });
            expect(covered, isTrue, reason: 'nothing on the floor at ${(i + .5) / 8} of the width');
          }
        }
      });
    }
  }

  test('going back replays the same fall', () {
    final pile = TicketPile(size: const Size(393, 851), films: 20)..moveTo(3);
    final before = [for (final t in pile.tickets) (t.x, t.y, t.angle)];
    pile
      ..moveTo(1)
      ..moveTo(3);
    expect([for (final t in pile.tickets) (t.x, t.y, t.angle)], before);
  });
}
