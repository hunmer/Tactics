"""Record a scene map cutscene as a silent MP4 using Godot and FFmpeg."""
from record_game import record, recording_parser

GREYSTONE = "d4d35c80-4afa-4359-9e30-0d0f74e5cd88"


def main():
    parser = recording_parser(__doc__)
    parser.add_argument("--map-id", default=GREYSTONE)
    parser.add_argument("--cutscene", default="inn_council_rift")
    parser.add_argument("--close-up", action="store_true", help="Zoom in and follow moving actors")
    args = parser.parse_args()
    record(args, "res://tools/record_cutscene.gd",
           [args.map_id, args.cutscene, "close" if args.close_up else "original"])


if __name__ == "__main__":
    main()
