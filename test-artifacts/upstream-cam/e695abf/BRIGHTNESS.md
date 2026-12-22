omacam e695abf vs cface47, same dark room, tfp kernel, mean grey level (0..1) of the JPEG:
- e695abf: 1x 0.031 -> 2x 0.052; 1x 0.065 -> 2x 0.103 (the room light varied a little)
- cface47: 1x 0.031 -> 2x 0.022
The 50 MP still at 2x is no longer darker than 1x. The log still prints "digital gain 1.00" for
it (the sensor's metadata); omacam applies the preview's gain itself.
