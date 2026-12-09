select(
    ($level == "" or .level == $level) and

    ($service == "" or .service == $service) and

    ($event == "" or .event == $event) and

    ($from == null or .epoch >= $from) and

    ($to == null or .epoch < $to)
)
