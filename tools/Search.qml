import QtQuick

// AI tool notion-calendar.search_events.
QtObject {
  required property var api
  function run(args, reply) {
    api.state.query(args.query ?? "", args.from ?? "", args.to ?? "", args.limit ?? 30,
      (r, why) => reply(r ? { data: r } : { error: why }));
  }
}
