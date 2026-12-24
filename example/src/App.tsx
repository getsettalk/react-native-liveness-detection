import { useEffect, useState } from 'react';
import {
  Image,
  Linking,
  Pressable,
  ScrollView,
  StyleSheet,
  Text,
  View,
} from 'react-native';
import {
  addProgressListener,
  clearPhotos,
  createRandomSteps,
  getCameraPermission,
  isAvailable,
  prepare,
  useLivenessDetection,
  type LivenessOptions,
} from 'react-native-liveness-detection';

const EXAMPLES: { title: string; options: () => LivenessOptions }[] = [
  {
    title: 'Random steps',
    options: () => ({ steps: createRandomSteps(2) }),
  },
  {
    title: 'All steps',
    options: () => ({
      steps: ['front', 'blink', 'smile', 'turn_left', 'turn_right'],
    }),
  },
  {
    title: 'Hindi, dark theme',
    options: () => ({
      steps: ['front', 'smile'],
      language: 'hi',
      theme: {
        background: '#101418',
        text: '#FFFFFF',
        mutedText: '#9AA4AF',
        accent: '#38BDF8',
        ring: '#2A323B',
      },
    }),
  },
  {
    title: 'Own colours and texts',
    options: () => ({
      steps: ['front', 'turn_left'],
      texts: {
        step_front: 'Hello! Look at me',
        step_turn_left: 'Show us your right ear',
        good: 'Perfect!',
      },
      theme: {
        background: '#FFF7ED',
        text: '#7C2D12',
        accent: '#EA580C',
        success: '#F59E0B',
        ring: '#FED7AA',
      },
      showStepCounter: false,
    }),
  },
];

export default function App() {
  const { status, result, error, start, reset } = useLivenessDetection();
  const [ready, setReady] = useState<boolean | null>(null);
  const [last, setLast] = useState('');

  useEffect(() => {
    prepare().then(setReady);
    return addProgressListener((p) =>
      setLast(
        `${p.index + 1}/${p.total} ${p.step}: ${p.type === 'hint' ? p.hint : p.type}`
      )
    );
  }, []);

  return (
    <ScrollView contentContainerStyle={styles.container}>
      <Text style={styles.title}>react-native-liveness-detection</Text>
      <Text style={styles.sub}>
        available: {String(isAvailable())} · camera: {getCameraPermission()} ·
        detector ready: {String(ready)}
      </Text>

      {EXAMPLES.map(({ title, options }) => (
        <Pressable
          key={title}
          style={styles.button}
          onPress={() => start(options())}
        >
          <Text style={styles.buttonText}>{title}</Text>
        </Pressable>
      ))}

      <Text style={styles.status}>
        {status}
        {error ? ` (${error.code}): ${error.message}` : ''}
        {result
          ? `: ${result.allDetected ? 'every step detected' : 'not every step detected'}, ${Math.round(result.durationMs / 1000)} s`
          : ''}
      </Text>
      <Text style={styles.sub}>{last}</Text>

      {error?.code === 'permission_blocked' && (
        <Pressable style={styles.button} onPress={() => Linking.openSettings()}>
          <Text style={styles.buttonText}>Open settings</Text>
        </Pressable>
      )}

      <View style={styles.photos}>
        {result?.photos.map((photo) => (
          <View key={photo.step} style={styles.photo}>
            <Image source={{ uri: photo.uri }} style={styles.image} />
            <Text style={styles.sub}>
              {photo.step} {photo.detected ? '✓' : '(manual)'}
              {'\n'}
              {photo.width}×{photo.height}, {Math.round(photo.size / 1024)} KB
            </Text>
          </View>
        ))}
      </View>

      {result && (
        <Pressable
          style={[styles.button, styles.secondary]}
          onPress={async () => {
            await clearPhotos();
            reset();
          }}
        >
          <Text style={styles.secondaryText}>Delete the photos</Text>
        </Pressable>
      )}
    </ScrollView>
  );
}

const styles = StyleSheet.create({
  container: {
    flexGrow: 1,
    alignItems: 'center',
    gap: 12,
    paddingHorizontal: 20,
    paddingVertical: 80,
    backgroundColor: '#FFFFFF',
  },
  title: { fontSize: 20, fontWeight: '700', color: '#1B1429' },
  sub: { fontSize: 13, color: '#6B6480', textAlign: 'center' },
  status: { fontSize: 16, color: '#1B1429', textAlign: 'center' },
  button: {
    width: '100%',
    padding: 16,
    borderRadius: 16,
    alignItems: 'center',
    backgroundColor: '#7C3AED',
  },
  buttonText: { color: '#FFFFFF', fontSize: 16, fontWeight: '600' },
  secondary: { backgroundColor: '#F3EEFE' },
  secondaryText: { color: '#7C3AED', fontSize: 16, fontWeight: '600' },
  photos: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    justifyContent: 'center',
    gap: 12,
  },
  photo: { width: 150 },
  image: { width: 150, height: 200, borderRadius: 12 },
});
