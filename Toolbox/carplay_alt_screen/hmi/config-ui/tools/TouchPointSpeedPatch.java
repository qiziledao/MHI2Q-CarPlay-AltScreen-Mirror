import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.io.InputStream;
import java.io.OutputStream;
import org.objectweb.asm.ClassReader;
import org.objectweb.asm.ClassVisitor;
import org.objectweb.asm.ClassWriter;
import org.objectweb.asm.MethodVisitor;
import org.objectweb.asm.Opcodes;

/**
 * Rewire the donated touchpoint cursor's fixed pixels-per-pad-unit constant.
 *
 * TouchPointEngine.attach() builds RawPadCursor.Calibration with two literal
 * 0.5 doubles.  This patch replaces each of them with a call to
 * TouchpadSpeed.pixelsPerUnit(), which reads [touchpad] speed from config.ini.
 */
public final class TouchPointSpeedPatch {
    private static final String TARGET_OWNER =
        "com/luka/carplay/touchpoint/TouchPointEngine";
    private static final String SPEED_OWNER =
        "com/luka/carplay/touchpoint/TouchpadSpeed";

    private TouchPointSpeedPatch() {}

    public static void main(String[] args) throws Exception {
        if (args.length != 2) {
            throw new IllegalArgumentException("usage: input.class output.class");
        }
        final int[] replaced = new int[1];
        InputStream in = new FileInputStream(args[0]);
        ClassReader reader;
        try { reader = new ClassReader(in); } finally { in.close(); }
        ClassWriter writer = new ClassWriter(reader, ClassWriter.COMPUTE_MAXS);
        ClassVisitor visitor = new ClassVisitor(Opcodes.ASM9, writer) {
            public MethodVisitor visitMethod(int access, String name,
                                             String descriptor,
                                             String signature,
                                             String[] exceptions) {
                MethodVisitor base = super.visitMethod(
                    access, name, descriptor, signature, exceptions);
                final boolean target =
                    "attach".equals(name) && "()Z".equals(descriptor);
                return new MethodVisitor(Opcodes.ASM9, base) {
                    public void visitLdcInsn(Object value) {
                        if (target && value instanceof Double
                                && ((Double) value).doubleValue() == 0.5d) {
                            replaced[0]++;
                            super.visitMethodInsn(
                                Opcodes.INVOKESTATIC, SPEED_OWNER,
                                "pixelsPerUnit", "()D", false);
                            return;
                        }
                        super.visitLdcInsn(value);
                    }
                };
            }
        };
        reader.accept(visitor, 0);
        if (replaced[0] != 2) {
            throw new IllegalStateException(
                "expected 2 cursor scale constants, patched=" + replaced[0]);
        }
        OutputStream out = new FileOutputStream(args[1]);
        try { out.write(writer.toByteArray()); } finally { out.close(); }
        System.out.println("TOUCHPOINT_SPEED_PATCH=PASS constants=" + replaced[0]);
    }
}
