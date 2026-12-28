// A unity-Nyquist-gain, single-pole high-pass filter for the 48 kHz ACP stream.
#ifndef AMDMicrophoneDCBlocker_hpp
#define AMDMicrophoneDCBlocker_hpp

class AMDMicrophoneDCBlocker {
    float previousInput = 0.0f;
    float previousOutput = 0.0f;
    bool primed = false;

public:
    static constexpr unsigned cutoffHz = 20;

    void reset() {
        primed = false;
    }

    float process(float input) {
        // Seed from the first sample of a new capture to avoid a DC step.
        if (!primed) {
            if (input == 0.0f) {
                return 0.0f;
            }
            primed = true;
            previousInput = input;
            previousOutput = 0.0f;
            return 0.0f;
        }

        // Bilinear transform at 20 Hz and 48 kHz. Keep state across callbacks.
        constexpr float pole = 0.99738543f;
        constexpr float gain = 0.99869272f;
        float output = gain * (input - previousInput) + pole * previousOutput;
        previousInput = input;
        // Avoid spending quiet intervals evaluating subnormal floats.
        previousOutput = (output > -1.0e-20f && output < 1.0e-20f) ? 0.0f : output;
        return previousOutput;
    }
};

#endif
