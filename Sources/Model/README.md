SFace (`face_recognition_sface_2021dec.onnx`) from the OpenCV Zoo, by Yaoyao Zhong and others, Apache License 2.0 (see LICENSE).
Changed for Onset: converted to Core ML with 8-bit weights. Its numbers agree with the original at a cosine of 0.998 or better.
It takes an aligned 112 x 112 face and gives 128 numbers. `build.sh` compiles it with `compile.swift`.
