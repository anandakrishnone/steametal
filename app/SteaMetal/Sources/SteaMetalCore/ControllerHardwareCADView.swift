import SwiftUI

// MARK: - 1:1 Native SwiftUI Dual-Angle Orthographic Hardware CAD (Locked 02 Projection Lines)

/// Pre-parsed static CAD geometry for zero-allocation 120Hz hardware rendering across all 4 locked controllers.
public enum ControllerCADGeometry {
    // 1. Xbox Series X|S (Microsoft official 0-perspective CAD, cx = 500, viewBox 80 96 840 590)
    public static let xboxShell: Path = SVGPathParser.parse(
        "M 366 120 C 420 117 580 117 634 120 C 686 122 738 128 776 160 C 800 184 818 225 838 274 C 864 340 890 420 904 494 C 914 548 912 596 890 634 C 874 658 848 676 828 676 C 818 676 808 668 794 650 C 766 616 728 562 694 528 C 674 512 656 508 626 508 L 374 508 C 344 508 326 512 306 528 C 272 562 234 616 206 650 C 192 668 182 676 172 676 C 152 676 126 658 110 634 C 88 596 86 548 96 494 C 110 420 136 340 162 274 C 182 225 200 184 224 160 C 262 128 314 122 366 120 Z"
    )
    public static let xboxLB: Path = SVGPathParser.parse(
        "M 224 160 C 242 129 278 110 322 106 L 344 106 C 354 106 360 110 368 120 C 316 122 262 128 224 160 Z"
    )
    public static let xboxRB: Path = SVGPathParser.parse(
        "M 776 160 C 758 129 722 110 678 106 L 656 106 C 646 106 640 110 632 120 C 684 122 738 128 776 160 Z"
    )
    public static let xboxGuideArcA: Path = SVGPathParser.parse(
        "M 476 151 C 488 153 502 162 514 176 C 522 186 527 196 529 204 C 524 205 520 205 517 204 C 513 193 505 182 496 173 C 487 164 479 158 473 156 Z"
    )
    public static let xboxGuideArcB: Path = SVGPathParser.parse(
        "M 524 151 C 512 153 498 162 486 176 C 478 186 473 196 471 204 C 476 205 480 205 483 204 C 487 193 495 182 504 173 C 513 164 521 158 527 156 Z"
    )
    public static let xboxDPadCross: Path = SVGPathParser.parse(
        "M 372 330 L 412 330 L 412 372 L 454 372 L 454 412 L 412 412 L 412 454 L 372 454 L 372 412 L 330 412 L 330 372 L 372 372 Z"
    )
    public static let xboxTopChassis: Path = SVGPathParser.parse(
        "M 186 148 C 192 96 232 62 304 58 C 366 55 426 66 500 66 C 574 66 634 55 696 58 C 768 62 808 96 814 148 C 815 162 800 168 770 168 L 230 168 C 200 168 185 162 186 148 Z"
    )
    public static let xboxTopLT: Path = SVGPathParser.parse(
        "M 244 108 L 254 38 C 258 18 276 10 300 10 C 324 10 342 18 346 38 L 356 108 Z"
    )
    public static let xboxTopRT: Path = SVGPathParser.parse(
        "M 644 108 L 654 38 C 658 18 676 10 700 10 C 724 10 742 18 746 38 L 756 108 Z"
    )
    public static let xboxTopLB: Path = SVGPathParser.parse(
        "M 218 144 C 220 114 246 100 298 100 L 374 100 C 383 100 388 106 388 116 L 388 141 C 388 148 381 153 372 153 L 234 153 C 223 153 217 150 218 144 Z"
    )
    public static let xboxTopRB: Path = SVGPathParser.parse(
        "M 782 144 C 780 114 754 100 702 100 L 626 100 C 617 100 612 106 612 116 L 612 141 C 612 148 619 153 628 153 L 766 153 C 777 153 783 150 782 144 Z"
    )

    // 2. PlayStation 5 DualSense (daidr/dualsense-tester MIT CAD, viewBox 0 118 1117 770)
    public static let ds5LeftHat: Path = SVGPathParser.parse(
        "M296.67,193.13c-5.48,-25.98 -25.74,-37.76 -62.28,-33.9c-40.74,4.3 -79.81,11.92 -115.42,22.31c-11.91,3.47 -23.49,8.27 -28.39,18.67c-91.01,192.96 -106.85,408.8 -55.91,643.08c2.95,13.56 9.05,24.22 21.05,32.1c5.84,3.84 12.59,7.06 21.89,9.45c21.56,5.53 31.04,-9.87 33.64,-23.76c33.42,-178.82 88.68,-342.35 191.66,-450.23c9.32,-9.76 18.18,-31.68 20.64,-51.73c0.97,-7.93 0.45,-15.33 -0.46,-22.04c-6.05,-44.41 -16.48,-96.9 -26.4,-143.95Z"
    )
    public static let ds5RightHat: Path = SVGPathParser.parse(
        "M820.72,193.13c5.48,-25.98 25.74,-37.76 62.28,-33.9c40.74,4.3 79.81,11.92 115.42,22.31c11.91,3.47 23.49,8.27 28.39,18.67c91.01,192.96 106.85,408.8 55.91,643.08c-2.95,13.56 -9.05,24.22 -21.05,32.1c-5.84,3.84 -12.59,7.06 -21.89,9.45c-21.56,5.53 -31.04,-9.87 -33.64,-23.76c-33.42,-178.82 -88.68,-342.35 -191.66,-450.23c-9.32,-9.76 -18.18,-31.68 -20.64,-51.73c-0.97,-7.93 -0.45,-15.33 0.46,-22.04c6.05,-44.41 16.48,-96.9 26.4,-143.95Z"
    )
    public static let ds5ChinBody: Path = SVGPathParser.parse(
        "M270,158 L847,158 L1018,881.75c-8.55,1.61 -62.36,4.09 -68.38,-3.15c-33.93,-40.83 -69.52,-154.24 -85.42,-196.14c-9.79,-25.81 -35.4,-37.88 -67.49,-40.69c-30.6,13.57 -45.15,13.98 -96.71,3.59l-280.23,0c-51.56,10.39 -66.11,9.98 -96.71,-3.59c-32.09,2.81 -57.7,14.87 -67.49,40.69c-15.89,41.9 -51.49,155.31 -85.42,196.14c-6.02,7.25 -59.83,4.76 -68.38,3.15 Z"
    )
    public static let ds5Touchpad: Path = SVGPathParser.parse(
        "M559.08,143.02c0,0 158.53,-0.81 226.56,15.5c12.44,2.98 21.24,14.51 19.47,24.64c-8.94,51.22 -20.35,109.03 -30.53,160.02c-8.03,40.22 -40.89,53.82 -68.43,53.69c-27.54,-0.12 -147.06,-0.56 -147.06,-0.56c0,0 -119.52,0.44 -147.06,0.56c-27.54,0.12 -60.4,-13.47 -68.43,-53.69c-10.18,-50.99 -21.59,-108.8 -30.53,-160.02c-1.77,-10.14 7.03,-21.66 19.47,-24.64c68.02,-16.3 226.56,-15.5 226.56,-15.5Z"
    )
    public static let ds5L1: Path = SVGPathParser.parse(
        "M122.51,180.51c0.74,-29.24 151.65,-71.59 148.1,-18.47c-9.52,-3.4 -21.56,-4.37 -36.23,-2.82c-39.39,4.15 -77.22,11.42 -111.87,21.29Z"
    )
    public static let ds5R1: Path = SVGPathParser.parse(
        "M995.68,180.42c-0.74,-29.24 -151.65,-71.59 -148.1,-18.47c9.52,-3.4 21.56,-4.37 36.23,-2.82c39.39,4.15 77.22,11.42 111.87,21.29Z"
    )
    public static let ds5DUp: Path = SVGPathParser.parse(
        "M213.49,272c0,-11.21 -9.09,-20.31 -20.31,-20.31l-28.89,0c-11.22,0 -20.31,9.09 -20.31,20.31l0,24.34c0,6.29 2.4,12.34 6.7,16.92c6.86,7.29 17.33,18.44 23.35,24.84c1.22,1.3 2.92,2.03 4.7,2.03c1.78,0 3.48,-0.74 4.7,-2.03c6.02,-6.4 16.49,-17.55 23.35,-24.84c4.31,-4.58 6.7,-10.63 6.7,-16.92Z"
    )
    public static let ds5DDown: Path = SVGPathParser.parse(
        "M213.49,443.09c0,11.22 -9.09,20.31 -20.31,20.31l-28.89,0c-11.22,0 -20.31,-9.09 -20.31,-20.31l0,-24.13c0,-6.41 2.49,-12.57 6.95,-17.18c6.88,-7.11 17.23,-17.8 23.17,-23.93c1.21,-1.25 2.89,-1.96 4.63,-1.96c1.75,0 3.42,0.71 4.63,1.96c5.94,6.13 16.28,16.82 23.17,23.93c4.46,4.61 6.95,10.77 6.95,17.18Z"
    )
    public static let ds5DRight: Path = SVGPathParser.parse(
        "M263.75,322.26c11.22,0 20.31,9.09 20.31,20.31l0,28.89c0,11.21 -9.09,20.31 -20.31,20.31l-24.35,0c-6.28,0 -12.32,-2.39 -16.9,-6.69c-7.08,-6.64 -17.75,-16.65 -23.91,-22.43c-1.27,-1.2 -2.01,-2.86 -2.04,-4.6c-0.03,-1.75 0.66,-3.43 1.89,-4.66c6.11,-6.09 16.81,-16.78 23.95,-23.9c4.63,-4.62 10.91,-7.22 17.45,-7.22Z"
    )
    public static let ds5DLeft: Path = SVGPathParser.parse(
        "M93.73,322.26c-11.21,0 -20.31,9.09 -20.31,20.31l0,28.89c0,11.21 9.09,20.31 20.31,20.31l24.35,0c6.28,0 12.32,-2.39 16.9,-6.69c7.08,-6.64 17.75,-16.65 23.91,-22.43c1.27,-1.2 2.01,-2.86 2.03,-4.6c0.03,-1.75 -0.66,-3.43 -1.89,-4.66c-6.11,-6.09 -16.81,-16.78 -23.95,-23.9c-4.63,-4.62 -10.9,-7.22 -17.45,-7.22Z"
    )
    public static let ds5Create: Path = SVGPathParser.parse(
        "M281.06,206.32l6.37,31.92c0,0 2.56,11.88 -11.72,14.73c-14.28,2.85 -16.48,-9.1 -16.48,-9.1l-6.4,-32.08c0,0 -2.56,-11.88 11.74,-14.65c14.3,-2.77 16.49,9.18 16.49,9.18Z"
    )
    public static let ds5Options: Path = SVGPathParser.parse(
        "M839.08,206.32l-6.37,31.92c0,0 -2.56,11.88 11.72,14.73c14.28,2.85 16.48,-9.1 16.48,-9.1l6.4,-32.08c0,0 2.56,-11.88 -11.74,-14.65c-14.3,-2.77 -16.49,9.18 -16.49,9.18Z"
    )
    public static let ds5Mute: Path = SVGPathParser.parse(
        "M590.06,591.27c0,-3.7 -3,-6.7 -6.7,-6.7l-48.57,0c-3.7,0 -6.7,3 -6.7,6.7c0,3.7 3,6.7 6.7,6.7l48.57,0c3.7,0 6.7,-3 6.7,-6.7Z"
    )
    public static let ds5PS: Path = SVGPathParser.parse(
        "M525.1,538.05c-6.33,-1.82 -7.38,-5.56 -4.51,-7.73c2.07,-1.36 4.45,-2.55 6.97,-3.44l0.23,-0.07l18.72,-6.71l0,7.71l-13.42,4.91c-2.35,0.91 -2.75,2.11 -0.8,2.75c0.97,0.25 2.09,0.39 3.24,0.39c1.64,0 3.21,-0.29 4.67,-0.82l-0.09,0.03l6.46,-2.35l0,6.92c-0.4,0.1 -0.85,0.15 -1.3,0.24c-2.07,0.36 -4.45,0.57 -6.88,0.57c-4.74,0 -9.3,-0.8 -13.55,-2.26l0.29,0.09l-0.04,-0.22Zm39.45,0.79l20.99,-7.58c2.38,-0.86 2.75,-2.08 0.82,-2.73c-0.97,-0.24 -2.08,-0.37 -3.22,-0.37c-1.66,0 -3.26,0.29 -4.73,0.81l0.1,-0.03l-14.02,5l0,-7.96l0.8,-0.28c2.8,-0.93 6.09,-1.65 9.49,-2.03l0.22,-0.02c1.25,-0.13 2.7,-0.21 4.16,-0.21c5.01,0 9.81,0.88 14.25,2.51l-0.29,-0.09c6.16,2 6.8,4.91 5.25,6.91c-1.49,1.49 -3.29,2.66 -5.3,3.42l-0.1,0.04l-28.48,10.36l0,-7.65l0.07,-0.08Zm-15.52,-54.15l0,58.5l13.05,4.2l0,-49.06c0,-2.3 1.01,-3.84 2.65,-3.3c2.12,0.6 2.53,2.71 2.53,5.02l0,19.59c8.14,3.98 14.54,-0.01 14.54,-10.51c0,-10.79 -3.75,-15.59 -14.8,-19.43c-4.76,-1.73 -10.78,-3.45 -16.93,-4.82l-1.04,-0.19Z"
    )
    public static let ds5TopChassis: Path = SVGPathParser.parse(
        "M 118 192 C 126 122 184 78 286 74 C 370 71 452 84 558.5 84 C 665 84 747 71 831 74 C 933 78 991 122 999 192 C 1001 212 978 220 936 220 L 181 220 C 139 220 116 212 118 192 Z"
    )
    public static let ds5TopL2: Path = SVGPathParser.parse(
        "M 168 142 L 182 48 C 188 20 212 12 246 12 C 280 12 304 20 310 48 L 324 142 Z"
    )
    public static let ds5TopR2: Path = SVGPathParser.parse(
        "M 793 142 L 807 48 C 813 20 837 12 871 12 C 905 12 929 20 935 48 L 949 142 Z"
    )
    public static let ds5TopL1: Path = SVGPathParser.parse(
        "M 142 188 C 145 148 184 128 258 128 L 318 128 C 330 128 338 136 338 148 L 338 184 C 338 194 330 200 316 200 L 164 200 C 149 200 141 196 142 188 Z"
    )
    public static let ds5TopR1: Path = SVGPathParser.parse(
        "M 975 188 C 972 148 933 128 859 128 L 799 128 C 787 128 779 136 779 148 L 779 184 C 779 194 787 200 801 200 L 953 200 C 968 200 976 196 975 188 Z"
    )

    // 3. PlayStation 4 DualShock 4 CUH-ZCT2 V2 (Sony photo-locked 1.61:1 CAD, viewBox 34 34 574 366)
    public static let ds4Shell: Path = SVGPathParser.parse(
        "M 115 56 C 142 54 172 54 195 57 C 206 59 220 59 230 57.5 L 412 57.5 C 422 59 436 59 447 57 C 470 54 500 54 527 56 C 548 76 565 112 575 156 C 586 206 595 262 595 308 C 595 344 584 371 558 381 C 540 387 518 385 504 373 C 488 358 474 326 461 286 C 456 271 452 263 447 261 A 55 55 0 0 1 371 260 L 271 260 A 55 55 0 0 1 195 261 C 190 263 186 271 181 286 C 168 326 154 358 138 373 C 124 385 102 387 84 381 C 58 371 47 344 47 308 C 47 262 56 206 67 156 C 77 112 94 76 115 56 Z"
    )
    public static let ds4L1: Path = SVGPathParser.parse("M 118 56 C 122 47 134 42 153 42 C 172 42 184 47 188 56 Z")
    public static let ds4R1: Path = SVGPathParser.parse("M 454 56 C 458 47 470 42 489 42 C 508 42 520 47 524 56 Z")
    public static let ds4DUp: Path = SVGPathParser.parse("M 134 97.5 C 134 94.5 137 93 147.5 93 C 158 93 161 94.5 161 97.5 L 161 122 C 161 125 159.5 127.5 157.5 129.5 L 149.8 137.2 C 148.5 138.5 146.5 138.5 145.2 137.2 L 137.5 129.5 C 135.5 127.5 134 125 134 122 Z")
    public static let ds4DDown: Path = SVGPathParser.parse("M 134 189.5 C 134 192.5 137 194 147.5 194 C 158 194 161 192.5 161 189.5 L 161 165 C 161 162 159.5 159.5 157.5 157.5 L 149.8 149.8 C 148.5 148.5 146.5 148.5 145.2 149.8 L 137.5 157.5 C 135.5 159.5 134 162 134 165 Z")
    public static let ds4DLeft: Path = SVGPathParser.parse("M 101.5 130 C 98.5 130 97 133 97 143.5 C 97 154 98.5 157 101.5 157 L 126 157 C 129 157 131.5 155.5 133.5 153.5 L 141.2 145.8 C 142.5 144.5 142.5 142.5 141.2 141.2 L 133.5 133.5 C 131.5 131.5 129 130 126 130 Z")
    public static let ds4DRight: Path = SVGPathParser.parse("M 193.5 130 C 196.5 130 198 133 198 143.5 C 198 154 196.5 157 193.5 157 L 169 157 C 166 157 163.5 155.5 161.5 153.5 L 153.8 145.8 C 152.5 144.5 152.5 142.5 153.8 141.2 L 161.5 133.5 C 163.5 131.5 166 130 169 130 Z")
    public static let ds4TopChassis: Path = SVGPathParser.parse(
        "M 76 100 C 82 64 114 42 164 40 C 206 38 256 45 321 45 C 386 45 436 38 478 40 C 528 42 560 64 566 100 C 567 110 554 115 530 115 L 112 115 C 88 115 75 110 76 100 Z"
    )
    public static let ds4TopL2: Path = SVGPathParser.parse("M 116 68 L 124 22 C 127 10 139 6 153 6 C 167 6 179 10 182 22 L 190 68 Z")
    public static let ds4TopR2: Path = SVGPathParser.parse("M 452 68 L 460 22 C 463 10 475 6 489 6 C 503 6 515 10 518 22 L 526 68 Z")
    public static let ds4TopL1: Path = SVGPathParser.parse("M 114 96 C 115 74 128 65 153 65 C 178 65 190 74 191 96 C 191 103 185 106 176 106 L 129 106 C 120 106 114 103 114 96 Z")
    public static let ds4TopR1: Path = SVGPathParser.parse("M 451 96 C 452 74 464 65 489 65 C 514 65 527 74 528 96 C 528 103 522 106 513 106 L 466 106 C 457 106 451 103 451 96 Z")
    public static let ds4TopDiffuser: Path = SVGPathParser.parse("M 266 95 L 303 73 C 313 68 329 68 339 73 L 376 95 C 378 97 376 100 371 100 L 271 100 C 266 100 264 97 266 95 Z")

    // 4. Nintendo Switch Pro (Photo-locked 1.51:1 horizontal stance, viewBox 38 58 868 576)
    public static let swProShell: Path = SVGPathParser.parse(
        "M 332 86 C 402 83 542 83 612 86 C 682 88 748 98 794 128 C 828 156 846 196 856 246 C 870 322 886 410 890 494 C 892 554 876 602 838 618 C 808 630 772 614 748 574 C 724 532 702 480 680 448 C 671 437 658 434 636 434 L 308 434 C 286 434 273 437 264 448 C 242 480 220 532 196 574 C 172 614 136 630 106 618 C 68 602 52 554 54 494 C 58 410 74 322 88 246 C 98 196 116 156 150 128 C 196 98 262 88 332 86 Z"
    )
    public static let swProLBmp: Path = SVGPathParser.parse(
        "M 148 128 C 176 98 222 79 276 74 C 306 71 324 77 336 86 C 272 88 200 98 148 128 Z"
    )
    public static let swProRBmp: Path = SVGPathParser.parse(
        "M 796 128 C 768 98 722 79 668 74 C 638 71 620 77 608 86 C 672 88 744 98 796 128 Z"
    )
    public static let swProGripL: Path = SVGPathParser.parse(
        "M 91 238 C 148 308 206 380 262 450 C 240 482 218 532 196 574 C 172 614 136 630 106 618 C 68 602 52 554 54 494 C 58 410 74 322 91 238 Z"
    )
    public static let swProGripR: Path = SVGPathParser.parse(
        "M 853 238 C 796 308 738 380 682 450 C 704 482 726 532 748 574 C 772 614 808 630 838 618 C 876 602 892 554 890 494 C 886 410 870 322 853 238 Z"
    )
    public static let swProSeamL: Path = SVGPathParser.parse("M 91 238 C 148 308 206 380 262 450")
    public static let swProSeamR: Path = SVGPathParser.parse("M 853 238 C 796 308 738 380 682 450")
    public static let swProDPad: Path = SVGPathParser.parse(
        "M 320 262 L 348 262 C 353 262 356 265 356 270 L 356 304 L 390 304 C 395 304 398 307 398 312 L 398 340 C 398 345 395 348 390 348 L 356 348 L 356 382 C 356 387 353 390 348 390 L 320 390 C 315 390 312 387 312 382 L 312 348 L 278 348 C 273 348 270 345 270 340 L 270 312 C 270 307 273 304 278 304 L 312 304 L 312 270 C 312 265 315 262 320 262 Z"
    )
    public static let swProTopChassis: Path = SVGPathParser.parse(
        "M 118 148 C 126 96 174 62 252 58 C 322 55 394 66 472 66 C 550 66 622 55 692 58 C 770 62 818 96 826 148 C 827 162 810 168 776 168 L 168 168 C 134 168 117 162 118 148 Z"
    )
    public static let swProTopZL: Path = SVGPathParser.parse("M 192 106 L 202 38 C 206 18 224 10 250 10 C 278 10 296 18 300 38 L 310 106 Z")
    public static let swProTopZR: Path = SVGPathParser.parse("M 634 106 L 644 38 C 648 18 666 10 694 10 C 720 10 738 18 742 38 L 752 106 Z")
    public static let swProTopL: Path = SVGPathParser.parse("M 144 142 C 146 112 174 98 232 98 L 322 98 C 332 98 338 104 338 114 L 338 140 C 338 148 332 152 320 152 L 160 152 C 149 152 143 148 144 142 Z")
    public static let swProTopR: Path = SVGPathParser.parse("M 800 142 C 798 112 770 98 712 98 L 622 98 C 612 98 606 104 606 114 L 606 140 C 606 148 612 152 624 152 L 784 152 C 795 152 801 148 800 142 Z")

    /// Calibrated display width keeping all 4 Dual-Angle CAD stacks within 405..414pt total height inside the 448pt Tester pane.
    public static func calibratedWidth(for kind: HardwareControllerKind) -> CGFloat {
        switch kind {
        case .xbox, .generic: return 410
        case .dualsense: return 414
        case .ds4: return 444
        case .switchPro, .joycon: return 424
        }
    }
}

/// Renders the locked Dual-Angle Orthographic `02 Projection Lines` hardware view for Xbox, DualSense, DualShock 4, and Switch Pro.
public struct ControllerHardwareCADView: View {
    public let kind: HardwareControllerKind
    public let diagnostics: LiveGamepadDiagnosticState
    public let isDark: Bool

    public init(kind: HardwareControllerKind, diagnostics: LiveGamepadDiagnosticState, isDark: Bool) {
        self.kind = kind
        self.diagnostics = diagnostics
        self.isDark = isDark
    }

    private var accentBlue: Color { Color(hex: 0x1C72E2) }
    private var projStroke: Color { isDark ? Color(hex: 0x74B8FF).opacity(0.28) : Color(hex: 0x1C72E2).opacity(0.28) }
    private var labelMuted: Color { isDark ? Color(hex: 0xF2F4F8).opacity(0.56) : Color(hex: 0x12151C).opacity(0.56) }

    public var body: some View {
        let width = ControllerCADGeometry.calibratedWidth(for: kind)
        switch kind {
        case .dualsense:
            dualSenseStack(width: width)
        case .ds4:
            dualShock4Stack(width: width)
        case .switchPro, .joycon:
            switchProStack(width: width)
        case .xbox, .generic:
            xboxStack(width: width)
        }
    }

    // MARK: - Projection Line Bridge

    private func projectionBridge(width: CGFloat, vbX: CGFloat, vbW: CGFloat, lines: [CGFloat]) -> some View {
        Canvas { ctx, size in
            let s = size.width / vbW
            let style = StrokeStyle(lineWidth: 1.2, dash: [4, 4])
            for x in lines {
                let px = (x - vbX) * s
                var p = Path()
                p.move(to: CGPoint(x: px, y: 2))
                p.addLine(to: CGPoint(x: px, y: size.height - 2))
                ctx.stroke(p, with: .color(projStroke), style: style)
            }
        }
        .frame(width: width, height: 20)
    }

    // MARK: - 1. Xbox Series X|S (Microsoft Official CAD)

    private func xboxStack(width: CGFloat) -> some View {
        let topH = round(width * (202.0 / 840.0))
        let frontH = round(width * (590.0 / 840.0))
        let lt = max(0, min(1, diagnostics.leftTrigger))
        let rt = max(0, min(1, diagnostics.rightTrigger))
        let lbOn = diagnostics.pressedButtons.contains(.leftShoulder)
        let rbOn = diagnostics.pressedButtons.contains(.rightShoulder)

        return VStack(spacing: 2) {
            Canvas { ctx, size in
                let s = size.width / 840.0
                ctx.scaleBy(x: s, y: s)
                ctx.translateBy(x: -80, y: 0)

                // LT & RT Triggers
                drawTrigger(&ctx, path: ControllerCADGeometry.xboxTopLT, value: lt, xMin: 236, width: 128, baseLine: 64, travelMax: 18)
                drawTrigger(&ctx, path: ControllerCADGeometry.xboxTopRT, value: rt, xMin: 636, width: 128, baseLine: 64, travelMax: 18)

                // Top Chassis
                ctx.fill(ControllerCADGeometry.xboxTopChassis, with: .linearGradient(
                    Gradient(colors: [Color(hex: 0x2A2F3B), Color(hex: 0x1A1E28), Color(hex: 0x0E1118)]),
                    startPoint: CGPoint(x: 500, y: 58), endPoint: CGPoint(x: 500, y: 168)
                ))
                ctx.stroke(ControllerCADGeometry.xboxTopChassis, with: .color(Color(hex: 0xD8E2F2).opacity(0.24)), lineWidth: 2.0)

                // Center Bridge + Sync + USB-C
                let bridge = Path(roundedRect: CGRect(x: 396, y: 100, width: 208, height: 54), cornerRadius: 12)
                ctx.fill(bridge, with: .color(Color(hex: 0x090B10)))
                ctx.stroke(bridge, with: .color(Color(hex: 0xD8E2F2).opacity(0.20)), lineWidth: 1.6)
                ctx.fill(Path(ellipseIn: CGRect(x: 426.5, y: 119.5, width: 15, height: 15)), with: .color(Color(hex: 0x1B202B)))
                ctx.stroke(Path(ellipseIn: CGRect(x: 426.5, y: 119.5, width: 15, height: 15)), with: .color(Color(hex: 0xD8E2F2).opacity(0.26)), lineWidth: 1.3)
                drawUSBC(&ctx, cx: 500, cy: 127, scale: 1.0)

                // LB & RB Bumpers
                drawTopBumper(&ctx, path: ControllerCADGeometry.xboxTopLB, pressed: lbOn, travel: lbOn ? 4 : 0)
                drawTopBumper(&ctx, path: ControllerCADGeometry.xboxTopRB, pressed: rbOn, travel: rbOn ? 4 : 0)

                // Asymmetric Side-Profile Sticks (cx=288 & cx=610)
                drawSideStick(&ctx, cx: 288 + CGFloat(diagnostics.leftStick.x * 16), yTop: 168, scale: 1.0)
                drawSideStick(&ctx, cx: 610 + CGFloat(diagnostics.rightStick.x * 16), yTop: 168, scale: 1.0)

                // Flanking Labels
                drawLabel(&ctx, text: String(format: "LT %.2f", lt), x: 224, y: 42, size: 21, anchor: .trailing, active: lt > 0.04)
                drawLabel(&ctx, text: "LB", x: 166, y: 132, size: 19, anchor: .trailing, active: lbOn)
                drawLabel(&ctx, text: String(format: "RT %.2f", rt), x: 776, y: 42, size: 21, anchor: .leading, active: rt > 0.04)
                drawLabel(&ctx, text: "RB", x: 834, y: 132, size: 19, anchor: .leading, active: rbOn)
            }
            .frame(width: width, height: topH)

            projectionBridge(width: width, vbX: 80, vbW: 840, lines: [300, 500, 700])

            Canvas { ctx, size in
                let s = size.width / 840.0
                ctx.scaleBy(x: s, y: s)
                ctx.translateBy(x: -80, y: -96)

                // LB & RB Crowns
                ctx.fill(ControllerCADGeometry.xboxLB, with: .color(lbOn ? accentBlue : Color(hex: 0x1A1E28)))
                ctx.stroke(ControllerCADGeometry.xboxLB, with: .color(lbOn ? Color(hex: 0x9BD0FF).opacity(0.88) : Color(hex: 0xDCE6F8).opacity(0.28)), lineWidth: 1.7)
                ctx.fill(ControllerCADGeometry.xboxRB, with: .color(rbOn ? accentBlue : Color(hex: 0x1A1E28)))
                ctx.stroke(ControllerCADGeometry.xboxRB, with: .color(rbOn ? Color(hex: 0x9BD0FF).opacity(0.88) : Color(hex: 0xDCE6F8).opacity(0.28)), lineWidth: 1.7)

                // Carbon Black Shell
                ctx.fill(ControllerCADGeometry.xboxShell, with: .linearGradient(
                    Gradient(colors: [Color(hex: 0x2A2F3B), Color(hex: 0x1B1F29), Color(hex: 0x10131A)]),
                    startPoint: CGPoint(x: 500, y: 117), endPoint: CGPoint(x: 500, y: 676)
                ))
                ctx.stroke(ControllerCADGeometry.xboxShell, with: .color(Color(hex: 0xD8E2F2).opacity(0.26)), style: StrokeStyle(lineWidth: 2.0, lineJoin: .round))

                // Guide Sphere (500, 176, r=33)
                let gdOn = diagnostics.pressedButtons.contains(.home)
                let gdOuter = Path(ellipseIn: CGRect(x: 465, y: 141, width: 70, height: 70))
                let gdInner = Path(ellipseIn: CGRect(x: 467, y: 143, width: 66, height: 66))
                ctx.fill(gdOuter, with: .color(Color(hex: 0x090B10)))
                ctx.fill(gdInner, with: .color(gdOn ? Color(hex: 0x60A5FA) : Color(hex: 0xF5F7FB)))
                ctx.drawLayer { layer in
                    layer.clip(to: gdInner)
                    layer.fill(ControllerCADGeometry.xboxGuideArcA, with: .color(Color(hex: 0x181C26)))
                    layer.fill(ControllerCADGeometry.xboxGuideArcB, with: .color(Color(hex: 0x181C26)))
                }

                // View, Menu, Share
                let vwOn = diagnostics.pressedButtons.contains(.options)
                let mnOn = diagnostics.pressedButtons.contains(.menu)
                drawSmallRoundKey(&ctx, cx: 440, cy: 260, r: 20, pressed: vwOn)
                ctx.stroke(Path(roundedRect: CGRect(x: 431.5, y: 253, width: 10, height: 8.5), cornerRadius: 1.2), with: .color(vwOn ? .white : Color(hex: 0xE4ECF8).opacity(0.82)), lineWidth: 1.8)
                ctx.fill(Path(roundedRect: CGRect(x: 437.5, y: 258, width: 10, height: 8.5), cornerRadius: 1.2), with: .color(vwOn ? accentBlue : Color(hex: 0x1E222E)))
                ctx.stroke(Path(roundedRect: CGRect(x: 437.5, y: 258, width: 10, height: 8.5), cornerRadius: 1.2), with: .color(vwOn ? .white : Color(hex: 0xE4ECF8).opacity(0.82)), lineWidth: 1.8)

                drawSmallRoundKey(&ctx, cx: 560, cy: 260, r: 20, pressed: mnOn)
                for dy: CGFloat in [-6, 0, 6] {
                    var line = Path()
                    line.move(to: CGPoint(x: 551, y: 260 + dy))
                    line.addLine(to: CGPoint(x: 569, y: 260 + dy))
                    ctx.stroke(line, with: .color(mnOn ? .white : Color(hex: 0xE4ECF8).opacity(0.84)), style: StrokeStyle(lineWidth: 2.1, lineCap: .round))
                }

                let shareRect = Path(roundedRect: CGRect(x: 477, y: 291, width: 46, height: 26), cornerRadius: 13)
                ctx.fill(shareRect, with: .linearGradient(Gradient(colors: [Color(hex: 0x2C3240), Color(hex: 0x141720)]), startPoint: CGPoint(x: 500, y: 291), endPoint: CGPoint(x: 500, y: 317)))
                ctx.stroke(shareRect, with: .color(Color(hex: 0xDCE6F8).opacity(0.24)), lineWidth: 1.4)
                var shGlyph = Path()
                shGlyph.move(to: CGPoint(x: 491, y: 304.5))
                shGlyph.addLine(to: CGPoint(x: 491, y: 309))
                shGlyph.addLine(to: CGPoint(x: 509, y: 309))
                shGlyph.addLine(to: CGPoint(x: 509, y: 304.5))
                shGlyph.move(to: CGPoint(x: 500, y: 306.5))
                shGlyph.addLine(to: CGPoint(x: 500, y: 297.5))
                shGlyph.move(to: CGPoint(x: 496, y: 301.2))
                shGlyph.addLine(to: CGPoint(x: 500, y: 297.2))
                shGlyph.addLine(to: CGPoint(x: 504, y: 301.2))
                ctx.stroke(shGlyph, with: .color(Color(hex: 0xE4ECF8).opacity(0.82)), style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))

                // Series X Faceted Hybrid Dish D-Pad (392, 392, r=68)
                let dOuter = Path(ellipseIn: CGRect(x: 324, y: 324, width: 136, height: 136))
                let dInner = Path(ellipseIn: CGRect(x: 328.5, y: 328.5, width: 127, height: 127))
                ctx.fill(dOuter, with: .color(Color(hex: 0x07080C)))
                ctx.stroke(dOuter, with: .color(Color(hex: 0xD8E2F2).opacity(0.20)), lineWidth: 1.6)
                ctx.fill(dInner, with: .radialGradient(Gradient(colors: [Color(hex: 0x161A24), Color(hex: 0x222734), Color(hex: 0x2E3545)]), center: CGPoint(x: 392, y: 392), startRadius: 4, endRadius: 68))
                var facets = Path()
                facets.move(to: CGPoint(x: 347, y: 347)); facets.addLine(to: CGPoint(x: 370, y: 370))
                facets.move(to: CGPoint(x: 437, y: 347)); facets.addLine(to: CGPoint(x: 414, y: 370))
                facets.move(to: CGPoint(x: 347, y: 437)); facets.addLine(to: CGPoint(x: 370, y: 414))
                facets.move(to: CGPoint(x: 437, y: 437)); facets.addLine(to: CGPoint(x: 414, y: 414))
                ctx.stroke(facets, with: .color(Color.black.opacity(0.46)), style: StrokeStyle(lineWidth: 2.0, lineCap: .round))
                ctx.fill(ControllerCADGeometry.xboxDPadCross, with: .color(Color(hex: 0x282E3C)))
                ctx.stroke(ControllerCADGeometry.xboxDPadCross, with: .color(Color(hex: 0xE2ECFC).opacity(0.22)), style: StrokeStyle(lineWidth: 1.35, lineJoin: .round))
                if diagnostics.pressedButtons.contains(.dpadUp) { ctx.fill(Path(roundedRect: CGRect(x: 373, y: 331, width: 38, height: 44), cornerRadius: 4), with: .color(accentBlue)) }
                if diagnostics.pressedButtons.contains(.dpadDown) { ctx.fill(Path(roundedRect: CGRect(x: 373, y: 409, width: 38, height: 44), cornerRadius: 4), with: .color(accentBlue)) }
                if diagnostics.pressedButtons.contains(.dpadLeft) { ctx.fill(Path(roundedRect: CGRect(x: 331, y: 373, width: 44, height: 38), cornerRadius: 4), with: .color(accentBlue)) }
                if diagnostics.pressedButtons.contains(.dpadRight) { ctx.fill(Path(roundedRect: CGRect(x: 409, y: 373, width: 44, height: 38), cornerRadius: 4), with: .color(accentBlue)) }
                ctx.fill(Path(ellipseIn: CGRect(x: 378, y: 378, width: 28, height: 28)), with: .color(Color(hex: 0x0C0F16).opacity(0.34)))

                // Y / B / A / X Buttons
                drawXboxABXY(&ctx, cx: 712, cy: 206, label: "Y", color: Color(hex: 0xFACC15), activeBg: Color(hex: 0xCA8A04), pressed: diagnostics.pressedButtons.contains(.north))
                drawXboxABXY(&ctx, cx: 768, cy: 260, label: "B", color: Color(hex: 0xEF4444), activeBg: Color(hex: 0xDC2626), pressed: diagnostics.pressedButtons.contains(.east))
                drawXboxABXY(&ctx, cx: 712, cy: 314, label: "A", color: Color(hex: 0x4ADE80), activeBg: Color(hex: 0x16A34A), pressed: diagnostics.pressedButtons.contains(.south))
                drawXboxABXY(&ctx, cx: 656, cy: 260, label: "X", color: Color(hex: 0x38BDF8), activeBg: Color(hex: 0x0284C7), pressed: diagnostics.pressedButtons.contains(.west))

                // Matte-Rubber Asymmetric Thumbsticks
                drawFrontStick(&ctx, cx: 288, cy: 262, wellR: 64, innerR: 54, capR: 49, vec: diagnostics.leftStick, pressed: diagnostics.pressedButtons.contains(.leftThumbstickButton))
                drawFrontStick(&ctx, cx: 610, cy: 384, wellR: 64, innerR: 54, capR: 49, vec: diagnostics.rightStick, pressed: diagnostics.pressedButtons.contains(.rightThumbstickButton))
            }
            .frame(width: width, height: frontH)
        }
    }

    // MARK: - 2. PlayStation 5 DualSense (Classic Symbols)

    private func dualSenseStack(width: CGFloat) -> some View {
        let topH = round(width * (268.0 / 1117.0))
        let frontH = round(width * (770.0 / 1117.0))
        let l2 = max(0, min(1, diagnostics.leftTrigger))
        let r2 = max(0, min(1, diagnostics.rightTrigger))
        let l1On = diagnostics.pressedButtons.contains(.leftShoulder)
        let r1On = diagnostics.pressedButtons.contains(.rightShoulder)

        return VStack(spacing: 2) {
            Canvas { ctx, size in
                let s = size.width / 1117.0
                ctx.scaleBy(x: s, y: s)

                drawTrigger(&ctx, path: ControllerCADGeometry.ds5TopL2, value: l2, xMin: 156, width: 180, baseLine: 86, travelMax: 24)
                drawTrigger(&ctx, path: ControllerCADGeometry.ds5TopR2, value: r2, xMin: 780, width: 180, baseLine: 86, travelMax: 24)

                ctx.fill(ControllerCADGeometry.ds5TopChassis, with: .linearGradient(
                    Gradient(colors: [Color(hex: 0x262B36), Color(hex: 0x171B24), Color(hex: 0x0D1017)]),
                    startPoint: CGPoint(x: 558, y: 74), endPoint: CGPoint(x: 558, y: 220)
                ))
                ctx.stroke(ControllerCADGeometry.ds5TopChassis, with: .color(Color(hex: 0xD8E2F2).opacity(0.24)), lineWidth: 2.6)

                // Center USB-C Bridge + Touchpad Lightbar Wrap
                let bridge = Path(roundedRect: CGRect(x: 356, y: 126, width: 405, height: 74), cornerRadius: 18)
                ctx.fill(bridge, with: .color(Color(hex: 0x080A0F)))
                ctx.stroke(bridge, with: .color(Color(hex: 0xD8E2F2).opacity(0.18)), lineWidth: 2.0)
                drawUSBC(&ctx, cx: 558.5, cy: 163, scale: 1.32)

                drawTopBumper(&ctx, path: ControllerCADGeometry.ds5TopL1, pressed: l1On, travel: l1On ? 5 : 0)
                drawTopBumper(&ctx, path: ControllerCADGeometry.ds5TopR1, pressed: r1On, travel: r1On ? 5 : 0)

                // Symmetrical Side-Profile Sticks (382 & 735)
                drawSideStick(&ctx, cx: 382 + CGFloat(diagnostics.leftStick.x * 22), yTop: 220, scale: 1.32)
                drawSideStick(&ctx, cx: 735 + CGFloat(diagnostics.rightStick.x * 22), yTop: 220, scale: 1.32)

                drawLabel(&ctx, text: String(format: "L2 %.2f", l2), x: 146, y: 64, size: 28, anchor: .trailing, active: l2 > 0.04)
                drawLabel(&ctx, text: "L1", x: 96, y: 174, size: 25, anchor: .trailing, active: l1On)
                drawLabel(&ctx, text: String(format: "R2 %.2f", r2), x: 970, y: 64, size: 28, anchor: .leading, active: r2 > 0.04)
                drawLabel(&ctx, text: "R1", x: 1020, y: 174, size: 25, anchor: .leading, active: r1On)
            }
            .frame(width: width, height: topH)

            projectionBridge(width: width, vbX: 0, vbW: 1117, lines: [246, 558.5, 871])

            Canvas { ctx, size in
                let s = size.width / 1117.0
                ctx.scaleBy(x: s, y: s)
                ctx.translateBy(x: 0, y: -118)

                // L1 / R1
                ctx.fill(ControllerCADGeometry.ds5L1, with: .color(l1On ? accentBlue : Color(hex: 0x1A1E28)))
                ctx.stroke(ControllerCADGeometry.ds5L1, with: .color(l1On ? Color(hex: 0x9BD0FF).opacity(0.88) : Color(hex: 0xDCE6F8).opacity(0.24)), lineWidth: 2.2)
                ctx.fill(ControllerCADGeometry.ds5R1, with: .color(r1On ? accentBlue : Color(hex: 0x1A1E28)))
                ctx.stroke(ControllerCADGeometry.ds5R1, with: .color(r1On ? Color(hex: 0x9BD0FF).opacity(0.88) : Color(hex: 0xDCE6F8).opacity(0.24)), lineWidth: 2.2)

                // Midnight Black Chin + Left/Right Shells
                ctx.fill(ControllerCADGeometry.ds5ChinBody, with: .color(Color(hex: 0x10131A)))
                ctx.stroke(ControllerCADGeometry.ds5ChinBody, with: .color(Color(hex: 0xD8E2F2).opacity(0.20)), lineWidth: 2.2)
                let wingGrad = GraphicsContext.Shading.linearGradient(
                    Gradient(colors: [Color(hex: 0x2B303D), Color(hex: 0x1B1F29), Color(hex: 0x11141C)]),
                    startPoint: CGPoint(x: 200, y: 158), endPoint: CGPoint(x: 200, y: 880)
                )
                ctx.fill(ControllerCADGeometry.ds5LeftHat, with: wingGrad)
                ctx.stroke(ControllerCADGeometry.ds5LeftHat, with: .color(Color(hex: 0xD8E2F2).opacity(0.26)), lineWidth: 2.5)
                ctx.fill(ControllerCADGeometry.ds5RightHat, with: wingGrad)
                ctx.stroke(ControllerCADGeometry.ds5RightHat, with: .color(Color(hex: 0xD8E2F2).opacity(0.26)), lineWidth: 2.5)

                // Touchpad + Subtle Lightbar Edges
                ctx.fill(ControllerCADGeometry.ds5Touchpad, with: .linearGradient(
                    Gradient(colors: [Color(hex: 0x222734), Color(hex: 0x151822)]),
                    startPoint: CGPoint(x: 559, y: 143), endPoint: CGPoint(x: 559, y: 397)
                ))
                ctx.stroke(ControllerCADGeometry.ds5Touchpad, with: .color(Color(hex: 0x52A8FF).opacity(0.45)), lineWidth: 2.6)

                // Create, Options, Mute, PS Logo
                ctx.fill(ControllerCADGeometry.ds5Create, with: .color(diagnostics.pressedButtons.contains(.options) ? accentBlue : Color(hex: 0x242936)))
                ctx.stroke(ControllerCADGeometry.ds5Create, with: .color(Color(hex: 0xDCE6F8).opacity(0.25)), lineWidth: 2.0)
                ctx.fill(ControllerCADGeometry.ds5Options, with: .color(diagnostics.pressedButtons.contains(.menu) ? accentBlue : Color(hex: 0x242936)))
                ctx.stroke(ControllerCADGeometry.ds5Options, with: .color(Color(hex: 0xDCE6F8).opacity(0.25)), lineWidth: 2.0)
                ctx.fill(ControllerCADGeometry.ds5Mute, with: .color(Color(hex: 0x242936)))
                ctx.fill(ControllerCADGeometry.ds5PS, with: .color(diagnostics.pressedButtons.contains(.home) ? accentBlue : Color(hex: 0xE2ECFC).opacity(0.75)))

                // D-Pad
                for (path, btn) in [
                    (ControllerCADGeometry.ds5DUp, GamepadButtonID.dpadUp),
                    (ControllerCADGeometry.ds5DDown, .dpadDown),
                    (ControllerCADGeometry.ds5DLeft, .dpadLeft),
                    (ControllerCADGeometry.ds5DRight, .dpadRight)
                ] {
                    let on = diagnostics.pressedButtons.contains(btn)
                    ctx.fill(path, with: .color(on ? accentBlue : Color(hex: 0x222734)))
                    ctx.stroke(path, with: .color(on ? Color(hex: 0x9BD0FF) : Color(hex: 0xDCE6F8).opacity(0.24)), lineWidth: 2.2)
                }

                // Classic Colored DualSense Action Symbols
                drawPSFaceButton(&ctx, cx: 938, cy: 282, r: 44, kind: .triangle, strokeColor: Color(hex: 0x45D9A8), pressed: diagnostics.pressedButtons.contains(.north), strokeW: 5.0)
                drawPSFaceButton(&ctx, cx: 1018, cy: 362, r: 44, kind: .circle, strokeColor: Color(hex: 0xF26D78), pressed: diagnostics.pressedButtons.contains(.east), strokeW: 5.0)
                drawPSFaceButton(&ctx, cx: 938, cy: 442, r: 44, kind: .cross, strokeColor: Color(hex: 0x6EA8FE), pressed: diagnostics.pressedButtons.contains(.south), strokeW: 5.0)
                drawPSFaceButton(&ctx, cx: 858, cy: 362, r: 44, kind: .square, strokeColor: Color(hex: 0xD891E6), pressed: diagnostics.pressedButtons.contains(.west), strokeW: 5.0)

                // Symmetrical DualSense Sticks
                drawFrontStick(&ctx, cx: 382, cy: 505, wellR: 84, innerR: 70, capR: 62, vec: diagnostics.leftStick, pressed: diagnostics.pressedButtons.contains(.leftThumbstickButton))
                drawFrontStick(&ctx, cx: 735, cy: 505, wellR: 84, innerR: 70, capR: 62, vec: diagnostics.rightStick, pressed: diagnostics.pressedButtons.contains(.rightThumbstickButton))
            }
            .frame(width: width, height: frontH)
        }
    }

    // MARK: - 3. PlayStation 4 DualShock 4 CUH-ZCT2 V2 (Jet Black)

    private func dualShock4Stack(width: CGFloat) -> some View {
        let topH = round(width * (137.0 / 574.0))
        let frontH = round(width * (366.0 / 574.0))
        let l2 = max(0, min(1, diagnostics.leftTrigger))
        let r2 = max(0, min(1, diagnostics.rightTrigger))
        let l1On = diagnostics.pressedButtons.contains(.leftShoulder)
        let r1On = diagnostics.pressedButtons.contains(.rightShoulder)

        return VStack(spacing: 2) {
            Canvas { ctx, size in
                let s = size.width / 574.0
                ctx.scaleBy(x: s, y: s)
                ctx.translateBy(x: -34, y: 0)

                drawTrigger(&ctx, path: ControllerCADGeometry.ds4TopL2, value: l2, xMin: 110, width: 86, baseLine: 42, travelMax: 12)
                drawTrigger(&ctx, path: ControllerCADGeometry.ds4TopR2, value: r2, xMin: 446, width: 86, baseLine: 42, travelMax: 12)

                ctx.fill(ControllerCADGeometry.ds4TopChassis, with: .linearGradient(
                    Gradient(colors: [Color(hex: 0x262B36), Color(hex: 0x181C25), Color(hex: 0x0E1118)]),
                    startPoint: CGPoint(x: 321, y: 40), endPoint: CGPoint(x: 321, y: 115)
                ))
                ctx.stroke(ControllerCADGeometry.ds4TopChassis, with: .color(Color(hex: 0xD8E2F2).opacity(0.24)), lineWidth: 1.5)

                // Recessed Top Micro-USB + Calm Frosted Translucent Diffuser Lens Below It
                let usbPocket = Path(roundedRect: CGRect(x: 303, y: 49, width: 36, height: 12), cornerRadius: 4)
                ctx.fill(usbPocket, with: .color(Color(hex: 0x07090E)))
                ctx.stroke(usbPocket, with: .color(Color(hex: 0xB8C6DC).opacity(0.36)), lineWidth: 1.0)

                ctx.fill(ControllerCADGeometry.ds4TopDiffuser, with: .linearGradient(
                    Gradient(colors: [Color(hex: 0x8BA6CA).opacity(0.26), Color(hex: 0x526B8F).opacity(0.16)]),
                    startPoint: CGPoint(x: 321, y: 69), endPoint: CGPoint(x: 321, y: 100)
                ))
                ctx.stroke(ControllerCADGeometry.ds4TopDiffuser, with: .color(Color(hex: 0xDCE8FA).opacity(0.26)), lineWidth: 1.1)

                drawTopBumper(&ctx, path: ControllerCADGeometry.ds4TopL1, pressed: l1On, travel: l1On ? 3 : 0)
                drawTopBumper(&ctx, path: ControllerCADGeometry.ds4TopR1, pressed: r1On, travel: r1On ? 3 : 0)

                // Symmetrical Side Sticks (232 & 410)
                drawSideStick(&ctx, cx: 232 + CGFloat(diagnostics.leftStick.x * 11), yTop: 115, scale: 0.68)
                drawSideStick(&ctx, cx: 410 + CGFloat(diagnostics.rightStick.x * 11), yTop: 115, scale: 0.68)

                drawLabel(&ctx, text: String(format: "L2 %.2f", l2), x: 102, y: 32, size: 15, anchor: .trailing, active: l2 > 0.04)
                drawLabel(&ctx, text: "L1", x: 66, y: 92, size: 14, anchor: .trailing, active: l1On)
                drawLabel(&ctx, text: String(format: "R2 %.2f", r2), x: 540, y: 32, size: 15, anchor: .leading, active: r2 > 0.04)
                drawLabel(&ctx, text: "R1", x: 576, y: 92, size: 14, anchor: .leading, active: r1On)
            }
            .frame(width: width, height: topH)

            projectionBridge(width: width, vbX: 34, vbW: 574, lines: [153, 321, 489])

            Canvas { ctx, size in
                let s = size.width / 574.0
                ctx.scaleBy(x: s, y: s)
                ctx.translateBy(x: -34, y: -34)

                // L1 / R1
                ctx.fill(ControllerCADGeometry.ds4L1, with: .color(l1On ? accentBlue : Color(hex: 0x1A1E28)))
                ctx.stroke(ControllerCADGeometry.ds4L1, with: .color(l1On ? Color(hex: 0x9BD0FF) : Color(hex: 0xDCE6F8).opacity(0.24)), lineWidth: 1.3)
                ctx.fill(ControllerCADGeometry.ds4R1, with: .color(r1On ? accentBlue : Color(hex: 0x1A1E28)))
                ctx.stroke(ControllerCADGeometry.ds4R1, with: .color(r1On ? Color(hex: 0x9BD0FF) : Color(hex: 0xDCE6F8).opacity(0.24)), lineWidth: 1.3)

                // Jet Black Shell
                ctx.fill(ControllerCADGeometry.ds4Shell, with: .linearGradient(
                    Gradient(colors: [Color(hex: 0x2A2F3B), Color(hex: 0x191D26), Color(hex: 0x10131A)]),
                    startPoint: CGPoint(x: 321, y: 54), endPoint: CGPoint(x: 321, y: 386)
                ))
                ctx.stroke(ControllerCADGeometry.ds4Shell, with: .color(Color(hex: 0xD8E2F2).opacity(0.26)), lineWidth: 1.5)

                // Touchpad + Orthogonal Square Micro-Dot Grid + V2 Lightbar Slit
                let tpRect = Path(roundedRect: CGRect(x: 229, y: 58, width: 184, height: 104), cornerRadius: 9)
                ctx.fill(tpRect, with: .color(Color(hex: 0x141822)))
                ctx.stroke(tpRect, with: .color(Color(hex: 0xDCE6F8).opacity(0.24)), lineWidth: 1.2)
                var slit = Path()
                slit.move(to: CGPoint(x: 242, y: 66))
                slit.addLine(to: CGPoint(x: 400, y: 66))
                ctx.stroke(slit, with: .color(Color(hex: 0x4E9CFF).opacity(0.75)), style: StrokeStyle(lineWidth: 2.2, lineCap: .round))
                for gx in stride(from: 241.0, through: 401.0, by: 6.4) {
                    for gy in stride(from: 74.0, through: 152.0, by: 6.4) {
                        ctx.fill(Path(ellipseIn: CGRect(x: gx - 0.85, y: gy - 0.85, width: 1.7, height: 1.7)), with: .color(Color.white.opacity(0.14)))
                    }
                }

                // Share & Options Pills
                ctx.fill(Path(roundedRect: CGRect(x: 204, y: 74, width: 14, height: 28), cornerRadius: 7), with: .color(diagnostics.pressedButtons.contains(.options) ? accentBlue : Color(hex: 0x242936)))
                ctx.fill(Path(roundedRect: CGRect(x: 424, y: 74, width: 14, height: 28), cornerRadius: 7), with: .color(diagnostics.pressedButtons.contains(.menu) ? accentBlue : Color(hex: 0x242936)))

                // 12-Hole Speaker Grille (5-4-3) + Round PS Button
                let rows: [(y: CGFloat, count: Int)] = [(178, 5), (185, 4), (192, 3)]
                for row in rows {
                    let startX = 321.0 - CGFloat(row.count - 1) * 4.0
                    for i in 0..<row.count {
                        ctx.fill(Path(ellipseIn: CGRect(x: startX + CGFloat(i) * 8.0 - 1.5, y: row.y - 1.5, width: 3, height: 3)), with: .color(Color.black.opacity(0.72)))
                    }
                }
                let psBtn = Path(ellipseIn: CGRect(x: 306, y: 213, width: 30, height: 30))
                ctx.fill(psBtn, with: .color(diagnostics.pressedButtons.contains(.home) ? accentBlue : Color(hex: 0x161A23)))
                ctx.stroke(psBtn, with: .color(Color(hex: 0xDCE6F8).opacity(0.28)), lineWidth: 1.2)

                // Recessed D-Pad Island + Arms
                ctx.stroke(Path(ellipseIn: CGRect(x: 84, y: 80, width: 127, height: 127)), with: .color(Color.white.opacity(0.08)), lineWidth: 1.0)
                for (path, btn) in [
                    (ControllerCADGeometry.ds4DUp, GamepadButtonID.dpadUp),
                    (ControllerCADGeometry.ds4DDown, .dpadDown),
                    (ControllerCADGeometry.ds4DLeft, .dpadLeft),
                    (ControllerCADGeometry.ds4DRight, .dpadRight)
                ] {
                    let on = diagnostics.pressedButtons.contains(btn)
                    ctx.fill(path, with: .color(on ? accentBlue : Color(hex: 0x242936)))
                    ctx.stroke(path, with: .color(on ? Color(hex: 0x9BD0FF) : Color(hex: 0xDCE6F8).opacity(0.22)), lineWidth: 1.1)
                }

                // Tight Delicate Sony Colored Action Buttons
                ctx.stroke(Path(ellipseIn: CGRect(x: 431, y: 80, width: 127, height: 127)), with: .color(Color.white.opacity(0.08)), lineWidth: 1.0)
                drawPSFaceButton(&ctx, cx: 494.5, cy: 102.5, r: 20, kind: .triangle, strokeColor: Color(hex: 0x45D9A8), pressed: diagnostics.pressedButtons.contains(.north), strokeW: 2.1)
                drawPSFaceButton(&ctx, cx: 535.5, cy: 143.5, r: 20, kind: .circle, strokeColor: Color(hex: 0xF26D78), pressed: diagnostics.pressedButtons.contains(.east), strokeW: 2.1)
                drawPSFaceButton(&ctx, cx: 494.5, cy: 184.5, r: 20, kind: .cross, strokeColor: Color(hex: 0x6EA8FE), pressed: diagnostics.pressedButtons.contains(.south), strokeW: 2.1)
                drawPSFaceButton(&ctx, cx: 453.5, cy: 143.5, r: 20, kind: .square, strokeColor: Color(hex: 0xD891E6), pressed: diagnostics.pressedButtons.contains(.west), strokeW: 2.1)

                // Symmetrical Deep-Pod Thumbsticks
                drawFrontStick(&ctx, cx: 232, cy: 224, wellR: 41, innerR: 34, capR: 29, vec: diagnostics.leftStick, pressed: diagnostics.pressedButtons.contains(.leftThumbstickButton))
                drawFrontStick(&ctx, cx: 410, cy: 224, wellR: 41, innerR: 34, capR: 29, vec: diagnostics.rightStick, pressed: diagnostics.pressedButtons.contains(.rightThumbstickButton))
            }
            .frame(width: width, height: frontH)
        }
    }

    // MARK: - 4. Nintendo Switch Pro (Charcoal Translucent, Seamless Bottom Chin)

    private func switchProStack(width: CGFloat) -> some View {
        let topH = round(width * (204.0 / 868.0))
        let frontH = round(width * (576.0 / 868.0))
        let zl = max(0, min(1, diagnostics.leftTrigger))
        let zr = max(0, min(1, diagnostics.rightTrigger))
        let lOn = diagnostics.pressedButtons.contains(.leftShoulder)
        let rOn = diagnostics.pressedButtons.contains(.rightShoulder)

        return VStack(spacing: 2) {
            Canvas { ctx, size in
                let s = size.width / 868.0
                ctx.scaleBy(x: s, y: s)
                ctx.translateBy(x: -38, y: 0)

                drawTrigger(&ctx, path: ControllerCADGeometry.swProTopZL, value: zl, xMin: 184, width: 134, baseLine: 64, travelMax: 18)
                drawTrigger(&ctx, path: ControllerCADGeometry.swProTopZR, value: zr, xMin: 626, width: 134, baseLine: 64, travelMax: 18)

                ctx.fill(ControllerCADGeometry.swProTopChassis, with: .linearGradient(
                    Gradient(colors: [Color(hex: 0x2B303D), Color(hex: 0x1A1E28), Color(hex: 0x0E1118)]),
                    startPoint: CGPoint(x: 472, y: 58), endPoint: CGPoint(x: 472, y: 168)
                ))
                ctx.stroke(ControllerCADGeometry.swProTopChassis, with: .color(Color(hex: 0xD8E2F2).opacity(0.24)), lineWidth: 2.0)

                let bridge = Path(roundedRect: CGRect(x: 356, y: 98, width: 232, height: 54), cornerRadius: 12)
                ctx.fill(bridge, with: .color(Color(hex: 0x090B10)))
                ctx.stroke(bridge, with: .color(Color(hex: 0xD8E2F2).opacity(0.20)), lineWidth: 1.6)
                ctx.fill(Path(ellipseIn: CGRect(x: 403, y: 118, width: 14, height: 14)), with: .color(Color(hex: 0x1C212C)))
                ctx.stroke(Path(ellipseIn: CGRect(x: 403, y: 118, width: 14, height: 14)), with: .color(Color(hex: 0xD8E2F2).opacity(0.26)), lineWidth: 1.3)
                drawUSBC(&ctx, cx: 472, cy: 125, scale: 1.0)
                ctx.fill(Path(ellipseIn: CGRect(x: 523, y: 122, width: 6, height: 6)), with: .color(Color(hex: 0xF59E0B).opacity(0.85)))

                drawTopBumper(&ctx, path: ControllerCADGeometry.swProTopL, pressed: lOn, travel: lOn ? 4 : 0)
                drawTopBumper(&ctx, path: ControllerCADGeometry.swProTopR, pressed: rOn, travel: rOn ? 4 : 0)

                drawSideStick(&ctx, cx: 234 + CGFloat(diagnostics.leftStick.x * 16), yTop: 168, scale: 1.0)
                drawSideStick(&ctx, cx: 588 + CGFloat(diagnostics.rightStick.x * 16), yTop: 168, scale: 1.0)

                drawLabel(&ctx, text: String(format: "ZL %.2f", zl), x: 176, y: 46, size: 21, anchor: .trailing, active: zl > 0.04)
                drawLabel(&ctx, text: "L", x: 100, y: 136, size: 19, anchor: .trailing, active: lOn)
                drawLabel(&ctx, text: String(format: "ZR %.2f", zr), x: 768, y: 46, size: 21, anchor: .leading, active: zr > 0.04)
                drawLabel(&ctx, text: "R", x: 844, y: 136, size: 19, anchor: .leading, active: rOn)
            }
            .frame(width: width, height: topH)

            projectionBridge(width: width, vbX: 38, vbW: 868, lines: [250, 472, 694])

            Canvas { ctx, size in
                let s = size.width / 868.0
                ctx.scaleBy(x: s, y: s)
                ctx.translateBy(x: -38, y: -58)

                // L & R Crowns
                ctx.fill(ControllerCADGeometry.swProLBmp, with: .color(lOn ? accentBlue : Color(hex: 0x1A1E28)))
                ctx.stroke(ControllerCADGeometry.swProLBmp, with: .color(lOn ? Color(hex: 0x9BD0FF) : Color(hex: 0xDCE6F8).opacity(0.26)), lineWidth: 1.7)
                ctx.fill(ControllerCADGeometry.swProRBmp, with: .color(rOn ? accentBlue : Color(hex: 0x1A1E28)))
                ctx.stroke(ControllerCADGeometry.swProRBmp, with: .color(rOn ? Color(hex: 0x9BD0FF) : Color(hex: 0xDCE6F8).opacity(0.26)), lineWidth: 1.7)

                // Charcoal Translucent Shell + Matte Diagonal Grips (Seamless Bottom Chin!)
                ctx.fill(ControllerCADGeometry.swProShell, with: .linearGradient(
                    Gradient(colors: [Color(hex: 0x333947), Color(hex: 0x222733), Color(hex: 0x171B24)]),
                    startPoint: CGPoint(x: 472, y: 83), endPoint: CGPoint(x: 472, y: 620)
                ))
                ctx.drawLayer { layer in
                    layer.clip(to: ControllerCADGeometry.swProShell)
                    let gripGrad = GraphicsContext.Shading.linearGradient(
                        Gradient(colors: [Color(hex: 0x272C38), Color(hex: 0x1B1F29)]),
                        startPoint: CGPoint(x: 140, y: 240), endPoint: CGPoint(x: 140, y: 620)
                    )
                    layer.fill(ControllerCADGeometry.swProGripL, with: gripGrad)
                    layer.fill(ControllerCADGeometry.swProGripR, with: gripGrad)
                    layer.stroke(ControllerCADGeometry.swProSeamL, with: .color(Color.white.opacity(0.14)), lineWidth: 2.0)
                    layer.stroke(ControllerCADGeometry.swProSeamR, with: .color(Color.white.opacity(0.14)), lineWidth: 2.0)
                }
                ctx.stroke(ControllerCADGeometry.swProShell, with: .color(Color(hex: 0xD8E2F2).opacity(0.26)), style: StrokeStyle(lineWidth: 2.0, lineJoin: .round))

                // D-Pad Cross
                ctx.fill(ControllerCADGeometry.swProDPad, with: .linearGradient(Gradient(colors: [Color(hex: 0x323846), Color(hex: 0x171A23)]), startPoint: CGPoint(x: 334, y: 262), endPoint: CGPoint(x: 334, y: 390)))
                ctx.stroke(ControllerCADGeometry.swProDPad, with: .color(Color(hex: 0x07080C)), style: StrokeStyle(lineWidth: 3.4, lineJoin: .round))
                if diagnostics.pressedButtons.contains(.dpadUp) { ctx.fill(Path(roundedRect: CGRect(x: 313, y: 263, width: 42, height: 44), cornerRadius: 5), with: .color(accentBlue)) }
                if diagnostics.pressedButtons.contains(.dpadDown) { ctx.fill(Path(roundedRect: CGRect(x: 313, y: 345, width: 42, height: 44), cornerRadius: 5), with: .color(accentBlue)) }
                if diagnostics.pressedButtons.contains(.dpadLeft) { ctx.fill(Path(roundedRect: CGRect(x: 271, y: 305, width: 44, height: 42), cornerRadius: 5), with: .color(accentBlue)) }
                if diagnostics.pressedButtons.contains(.dpadRight) { ctx.fill(Path(roundedRect: CGRect(x: 353, y: 305, width: 44, height: 42), cornerRadius: 5), with: .color(accentBlue)) }

                // Minus, Plus, Matte Square Capture Key (shallow circular indent), Round Home with NFC Halo
                let minOn = diagnostics.pressedButtons.contains(.options)
                let plsOn = diagnostics.pressedButtons.contains(.menu)
                let homOn = diagnostics.pressedButtons.contains(.home)
                drawSmallRoundKey(&ctx, cx: 368, cy: 152, r: 18.5, pressed: minOn)
                ctx.fill(Path(roundedRect: CGRect(x: 359, y: 150.2, width: 18, height: 3.6), cornerRadius: 1.8), with: .color(minOn ? .white : Color(hex: 0xE2EAF8).opacity(0.64)))
                drawSmallRoundKey(&ctx, cx: 576, cy: 152, r: 18.5, pressed: plsOn)
                var plusP = Path()
                plusP.move(to: CGPoint(x: 567, y: 152)); plusP.addLine(to: CGPoint(x: 585, y: 152))
                plusP.move(to: CGPoint(x: 576, y: 143)); plusP.addLine(to: CGPoint(x: 576, y: 161))
                ctx.stroke(plusP, with: .color(plsOn ? .white : Color(hex: 0xE2EAF8).opacity(0.64)), style: StrokeStyle(lineWidth: 3.4, lineCap: .round))

                ctx.fill(Path(roundedRect: CGRect(x: 392.5, y: 194.5, width: 35, height: 35), cornerRadius: 6.5), with: .color(Color(hex: 0x090B10)))
                let capRect = Path(roundedRect: CGRect(x: 394.5, y: 196.5, width: 31, height: 31), cornerRadius: 5)
                ctx.fill(capRect, with: .linearGradient(Gradient(colors: [Color(hex: 0x323846), Color(hex: 0x171A23)]), startPoint: CGPoint(x: 410, y: 196), endPoint: CGPoint(x: 410, y: 228)))
                ctx.stroke(capRect, with: .color(Color(hex: 0xDCE6F8).opacity(0.24)), lineWidth: 1.3)
                let capDimple = Path(ellipseIn: CGRect(x: 402.2, y: 204.2, width: 15.6, height: 15.6))
                ctx.fill(capDimple, with: .color(Color(hex: 0x222733)))
                ctx.stroke(capDimple, with: .color(Color(hex: 0xDCE6F8).opacity(0.24)), lineWidth: 1.15)

                let homHalo = Path(ellipseIn: CGRect(x: 511.5, y: 189.5, width: 45, height: 45))
                ctx.fill(homHalo, with: .color(homOn ? Color(hex: 0x1D4A8F) : Color(hex: 0x182030)))
                ctx.stroke(homHalo, with: .color(homOn ? Color(hex: 0x8AC6FF) : Color(hex: 0x82AFF5).opacity(0.50)), lineWidth: 2.6)
                drawSmallRoundKey(&ctx, cx: 534, cy: 212, r: 16.8, pressed: homOn)

                // X / A / B / Y
                drawSwitchFaceBtn(&ctx, cx: 702, cy: 158, label: "X", pressed: diagnostics.pressedButtons.contains(.north))
                drawSwitchFaceBtn(&ctx, cx: 764, cy: 216, label: "A", pressed: diagnostics.pressedButtons.contains(.east))
                drawSwitchFaceBtn(&ctx, cx: 706, cy: 274, label: "B", pressed: diagnostics.pressedButtons.contains(.south))
                drawSwitchFaceBtn(&ctx, cx: 644, cy: 215, label: "Y", pressed: diagnostics.pressedButtons.contains(.west))

                // Asymmetric Sticks
                drawFrontStick(&ctx, cx: 234, cy: 204, wellR: 62, innerR: 51, capR: 44, vec: diagnostics.leftStick, pressed: diagnostics.pressedButtons.contains(.leftThumbstickButton))
                drawFrontStick(&ctx, cx: 588, cy: 324, wellR: 62, innerR: 51, capR: 44, vec: diagnostics.rightStick, pressed: diagnostics.pressedButtons.contains(.rightThumbstickButton))
            }
            .frame(width: width, height: frontH)
        }
    }

    // MARK: - Shared Precision Drawing Primitives

    private func drawTrigger(_ ctx: inout GraphicsContext, path: Path, value: Double, xMin: CGFloat, width: CGFloat, baseLine: CGFloat, travelMax: CGFloat) {
        let clamped = max(0, min(1, value))
        let travel = CGFloat(clamped) * travelMax
        ctx.drawLayer { layer in
            layer.translateBy(x: 0, y: travel)
            layer.fill(path, with: .linearGradient(Gradient(colors: [Color(hex: 0x2C3242), Color(hex: 0x171B25), Color(hex: 0x0B0D14)]), startPoint: CGPoint(x: xMin, y: 10), endPoint: CGPoint(x: xMin, y: baseLine + 50)))
            if clamped > 0.005 {
                let visBase = baseLine - travel
                let fillTop = visBase - max(10, visBase - 10) * CGFloat(clamped)
                layer.drawLayer { clipLayer in
                    clipLayer.clip(to: path)
                    clipLayer.fill(Path(CGRect(x: xMin, y: fillTop, width: width, height: 150)), with: .color(accentBlue.opacity(0.88)))
                }
            }
            layer.stroke(path, with: .color(clamped > 0.04 ? Color(hex: 0x82C0FF).opacity(0.78) : Color(hex: 0xD8E2F2).opacity(0.28)), lineWidth: 2.0)
        }
    }

    private func drawTopBumper(_ ctx: inout GraphicsContext, path: Path, pressed: Bool, travel: CGFloat) {
        ctx.drawLayer { layer in
            layer.translateBy(x: 0, y: travel)
            layer.fill(path, with: .color(pressed ? accentBlue : Color(hex: 0x181C26)))
            layer.stroke(path, with: .color(pressed ? Color(hex: 0x82C0FF).opacity(0.80) : Color(hex: 0xD8E2F2).opacity(0.26)), lineWidth: 1.9)
        }
    }

    private func drawUSBC(_ ctx: inout GraphicsContext, cx: CGFloat, cy: CGFloat, scale: CGFloat) {
        let w = 48 * scale, h = 21 * scale
        let outer = Path(roundedRect: CGRect(x: cx - w / 2, y: cy - h / 2, width: w, height: h), cornerRadius: h / 2)
        ctx.fill(outer, with: .color(Color(hex: 0x020305)))
        ctx.stroke(outer, with: .color(Color(hex: 0x9CA9C0).opacity(0.68)), lineWidth: 1.5 * scale)
        let tongue = Path(roundedRect: CGRect(x: cx - 13.5 * scale, y: cy - 1.8 * scale, width: 27 * scale, height: 3.6 * scale), cornerRadius: 1.8 * scale)
        ctx.fill(tongue, with: .color(Color(hex: 0x2A3140)))
    }

    private func drawSideStick(_ ctx: inout GraphicsContext, cx: CGFloat, yTop: CGFloat, scale: CGFloat) {
        let stem = Path(roundedRect: CGRect(x: cx - 14 * scale, y: yTop, width: 28 * scale, height: 11 * scale), cornerRadius: 4 * scale)
        ctx.fill(stem, with: .color(Color(hex: 0x10131B)))
        ctx.stroke(stem, with: .color(Color(hex: 0xD8E2F2).opacity(0.18)), lineWidth: 1.2 * scale)
        let cap = Path(roundedRect: CGRect(x: cx - 45 * scale, y: yTop + 4 * scale, width: 90 * scale, height: 22 * scale), cornerRadius: 10 * scale)
        ctx.fill(cap, with: .linearGradient(Gradient(colors: [Color(hex: 0x1C202A), Color(hex: 0x323847), Color(hex: 0x11141C)]), startPoint: CGPoint(x: cx, y: yTop + 4 * scale), endPoint: CGPoint(x: cx, y: yTop + 26 * scale)))
        ctx.stroke(cap, with: .color(Color(hex: 0xD8E2F2).opacity(0.28)), lineWidth: 1.6 * scale)
    }

    private func drawFrontStick(_ ctx: inout GraphicsContext, cx: CGFloat, cy: CGFloat, wellR: CGFloat, innerR: CGFloat, capR: CGFloat, vec: StickAxisVector, pressed: Bool) {
        let well = Path(ellipseIn: CGRect(x: cx - wellR, y: cy - wellR, width: wellR * 2, height: wellR * 2))
        ctx.fill(well, with: .radialGradient(Gradient(colors: [Color(hex: 0x0A0C11), Color(hex: 0x171B24), Color(hex: 0x272D3A)]), center: CGPoint(x: cx, y: cy - wellR * 0.12), startRadius: 4, endRadius: wellR))
        ctx.stroke(well, with: .color(pressed ? Color(hex: 0x82C0FF).opacity(0.55) : Color(hex: 0xD8E2F2).opacity(0.16)), lineWidth: 1.5)
        let inner = Path(ellipseIn: CGRect(x: cx - innerR, y: cy - innerR, width: innerR * 2, height: innerR * 2))
        ctx.fill(inner, with: .color(Color(hex: 0x06070A)))

        let dx = CGFloat(vec.x) * (wellR * 0.25)
        let dy = -CGFloat(vec.y) * (wellR * 0.25)
        let scx = cx + dx, scy = cy + dy
        let cap = Path(ellipseIn: CGRect(x: scx - capR, y: scy - capR, width: capR * 2, height: capR * 2))
        ctx.fill(cap, with: pressed ? .color(Color(hex: 0x1B4A94)) : .linearGradient(Gradient(colors: [Color(hex: 0x3E4555), Color(hex: 0x242934), Color(hex: 0x141720)]), startPoint: CGPoint(x: scx, y: scy - capR), endPoint: CGPoint(x: scx, y: scy + capR)))
        ctx.stroke(cap, with: .color(pressed ? Color(hex: 0x78BFFF) : Color(hex: 0xE2ECFC).opacity(0.32)), lineWidth: 1.6)
        let dishR = capR * 0.74
        ctx.fill(Path(ellipseIn: CGRect(x: scx - dishR, y: scy - dishR, width: dishR * 2, height: dishR * 2)), with: .color(pressed ? Color(hex: 0x13356C) : Color(hex: 0x12151D)))
        let domeR = capR * 0.55
        ctx.fill(Path(ellipseIn: CGRect(x: scx - domeR, y: scy - domeR, width: domeR * 2, height: domeR * 2)), with: .radialGradient(Gradient(colors: [pressed ? Color(hex: 0x225BB0) : Color(hex: 0x2C313F), pressed ? Color(hex: 0x184384) : Color(hex: 0x12151D)]), center: CGPoint(x: scx, y: scy - domeR * 0.2), startRadius: 2, endRadius: domeR))
    }

    private func drawSmallRoundKey(_ ctx: inout GraphicsContext, cx: CGFloat, cy: CGFloat, r: CGFloat, pressed: Bool) {
        let p = Path(ellipseIn: CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2))
        ctx.fill(p, with: pressed ? .color(accentBlue) : .linearGradient(Gradient(colors: [Color(hex: 0x2C3240), Color(hex: 0x141720)]), startPoint: CGPoint(x: cx, y: cy - r), endPoint: CGPoint(x: cx, y: cy + r)))
        ctx.stroke(p, with: .color(pressed ? Color(hex: 0x92C8FF) : Color(hex: 0xDCE6F8).opacity(0.24)), lineWidth: 1.4)
    }

    private func drawXboxABXY(_ ctx: inout GraphicsContext, cx: CGFloat, cy: CGFloat, label: String, color: Color, activeBg: Color, pressed: Bool) {
        ctx.fill(Path(ellipseIn: CGRect(x: cx - 31.2, y: cy - 31.2, width: 62.4, height: 62.4)), with: .color(Color(hex: 0x080A0F)))
        let cap = Path(ellipseIn: CGRect(x: cx - 28.5, y: cy - 28.5, width: 57, height: 57))
        ctx.fill(cap, with: pressed ? .color(activeBg) : .linearGradient(Gradient(colors: [Color(hex: 0x2C3240), Color(hex: 0x141720)]), startPoint: CGPoint(x: cx, y: cy - 28.5), endPoint: CGPoint(x: cx, y: cy + 28.5)))
        ctx.stroke(cap, with: .color(pressed ? Color.white.opacity(0.65) : Color(hex: 0xDCE6F8).opacity(0.24)), lineWidth: 1.4)
        let txt = Text(label).font(.system(size: 29, weight: .bold)).foregroundStyle(pressed ? Color.white : color)
        ctx.draw(txt, at: CGPoint(x: cx, y: cy), anchor: .center)
    }

    private func drawSwitchFaceBtn(_ ctx: inout GraphicsContext, cx: CGFloat, cy: CGFloat, label: String, pressed: Bool) {
        let cap = Path(ellipseIn: CGRect(x: cx - 28.5, y: cy - 28.5, width: 57, height: 57))
        ctx.fill(cap, with: pressed ? .color(accentBlue) : .linearGradient(Gradient(colors: [Color(hex: 0x323846), Color(hex: 0x171A23)]), startPoint: CGPoint(x: cx, y: cy - 28.5), endPoint: CGPoint(x: cx, y: cy + 28.5)))
        ctx.stroke(cap, with: .color(pressed ? Color(hex: 0x9BD0FF) : Color(hex: 0xDCE6F8).opacity(0.24)), lineWidth: 1.5)
        let txt = Text(label).font(.system(size: 25, weight: .semibold)).foregroundStyle(pressed ? Color.white : Color(hex: 0xE6EEFA).opacity(0.82))
        ctx.draw(txt, at: CGPoint(x: cx, y: cy), anchor: .center)
    }

    private enum PSFaceSymbol { case triangle, circle, cross, square }

    private func drawPSFaceButton(_ ctx: inout GraphicsContext, cx: CGFloat, cy: CGFloat, r: CGFloat, kind: PSFaceSymbol, strokeColor: Color, pressed: Bool, strokeW: CGFloat) {
        let cap = Path(ellipseIn: CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2))
        ctx.fill(cap, with: pressed ? .color(accentBlue) : .linearGradient(Gradient(colors: [Color(hex: 0x2B303E), Color(hex: 0x151822)]), startPoint: CGPoint(x: cx, y: cy - r), endPoint: CGPoint(x: cx, y: cy + r)))
        ctx.stroke(cap, with: .color(pressed ? Color(hex: 0x9BD0FF) : Color(hex: 0xDCE6F8).opacity(0.24)), lineWidth: strokeW * 0.45)

        let col = pressed ? Color.white : strokeColor
        let g = r * 0.48
        var sym = Path()
        switch kind {
        case .triangle:
            sym.move(to: CGPoint(x: cx, y: cy - g))
            sym.addLine(to: CGPoint(x: cx + g, y: cy + g * 0.85))
            sym.addLine(to: CGPoint(x: cx - g, y: cy + g * 0.85))
            sym.closeSubpath()
        case .circle:
            sym = Path(ellipseIn: CGRect(x: cx - g, y: cy - g, width: g * 2, height: g * 2))
        case .square:
            sym = Path(CGRect(x: cx - g * 0.86, y: cy - g * 0.86, width: g * 1.72, height: g * 1.72))
        case .cross:
            let d = g * 0.84
            sym.move(to: CGPoint(x: cx - d, y: cy - d)); sym.addLine(to: CGPoint(x: cx + d, y: cy + d))
            sym.move(to: CGPoint(x: cx + d, y: cy - d)); sym.addLine(to: CGPoint(x: cx - d, y: cy + d))
        }
        ctx.stroke(sym, with: .color(col), style: StrokeStyle(lineWidth: strokeW, lineCap: .round, lineJoin: .round))
    }

    private func drawLabel(_ ctx: inout GraphicsContext, text: String, x: CGFloat, y: CGFloat, size: CGFloat, anchor: UnitPoint, active: Bool) {
        let resolved = Text(text).font(.system(size: size, weight: .semibold).monospacedDigit()).foregroundStyle(active ? accentBlue : labelMuted)
        ctx.draw(resolved, at: CGPoint(x: x, y: y), anchor: anchor)
    }
}
